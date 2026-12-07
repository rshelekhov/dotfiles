#!/bin/bash
# What the Rex tab holding this panel is working on, as JSON:
#   {"issue": {"key": "ABC-123", "data": <linear.sh issue>}, "ports": [{"port": 3000, "name": "next"}]}
#
# issue: the Linear issue key (ABC-123) in the git branch of the tab's panes,
#        the focused pane first; ABC must be a team of a saved Linear workspace.
# ports: TCP ports the tab's programs listen on. Ports held by Claude Code or
#        by what it starts directly (MCP servers) are left out; a dev server an
#        agent starts through a shell is kept, also after that agent's session
#        ended (no terminal left, running inside one of the tab's git repos).
#
# Usage: tab.sh   (inside the panel, which has REX_BLOCK)

here=$(cd "$(dirname "$0")" && pwd)
export GIT_OPTIONAL_LOCKS=0

sid=$(rex whoami --json 2>/dev/null | jq -r '.session_id // empty')
[ -n "$sid" ] && [ -n "$REX_BLOCK" ] || { echo '{}'; exit 0; }

# The tab's terminal blocks other than this panel, focused one first.
blocks=$(rex api call session.view "{\"session_id\":\"$sid\"}" 2>/dev/null | jq -r --arg me "$REX_BLOCK" '
  first(.windows[] | select([.layers[].blocks[].block_id] | index($me))) as $w
  | [$w.layers[].blocks[] | select(.block_id != $me and (.flavor | startswith("com.superlogical.terminal")))]
  | (map(select(.block_id == $w.focused_block_id)) + map(select(.block_id != $w.focused_block_id)))
  | .[].block_id')

SHELLS=" zsh bash sh fish dash -zsh -bash "
# Is this pid a dev server rather than Claude Code's own process or its MCP server?
dev_process() {
  local pid=$1 comm seen_shell=0 i
  for ((i = 0; i < 12 && pid > 1; i++)); do
    comm=$(ps -o comm= -p "$pid" 2>/dev/null) || return 0
    comm=${comm##*/}
    case "$comm" in
      claude) [ $seen_shell = 1 ]; return ;;
    esac
    case "$SHELLS" in *" $comm "*) seen_shell=1 ;; esac
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    [ -n "$pid" ] || return 0
  done
  return 0
}

# A short name for the server: a known tool in its command line, else the program.
server_name() {
  local cmd; cmd=$(ps -o command= -p "$1" 2>/dev/null)
  for t in next vite astro remix nuxt storybook wrangler webpack expo tsx nodemon nest uvicorn gunicorn rails django flask hugo jekyll; do
    case "$cmd" in *"$t"*) echo "$t"; return ;; esac
  done
  echo "${2:-server}"
}

# The Linear issue key in a branch name: the first ABC-123 whose ABC is a team of
# a saved Linear workspace (see linear.sh). With no workspace saved yet, the
# first one that isn't a common branch word (fix-9, issue-20, release-2).
teams=$(jq -r '[.workspaces[]?.teams[]?] | join(" ")' \
  "${XDG_STATE_HOME:-$HOME/.local/state}/tab-status/linear-workspaces.json" 2>/dev/null)
NOT_TEAMS=" FIX FEAT FEATURE CHORE DOCS DOC ISSUE ISSUES HOTFIX RELEASE BUG BUGFIX REFACTOR TEST TESTS CI BUILD PERF STYLE REVERT WIP V VERSION DEPENDABOT RENOVATE "
issue_key() {
  local k
  for k in $(printf '%s' "$1" | grep -oE '[A-Za-z][A-Za-z0-9]{0,9}-[0-9]+' | tr '[:lower:]' '[:upper:]'); do
    if [ -n "$teams" ]; then
      case " $teams " in *" ${k%-*} "*) echo "$k"; return ;; esac
    else
      case "$NOT_TEAMS" in *" ${k%-*} "*) ;; *) echo "$k"; return ;; esac
    fi
  done
}

blockdir=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status/blocks
key=""; ports="[]"; seen=" "; roots=""
add_port() { # PORT PID NAME
  case "$seen" in *" $1 "*) return ;; esac
  seen="$seen$1 "
  ports=$(jq -c --argjson p "$1" --arg n "$(server_name "$2" "$3")" '. + [{port: $p, name: $n}]' <<<"$ports")
}
for b in $blocks; do
  # Where Claude Code in this block works now (statusline.sh writes it while
  # claude is in the foreground), then the foreground process's own cwd.
  proc=$(rex block call -b "$b" process 2>/dev/null)
  cwds=$(jq -r '.foreground.cwd // .child.cwd // empty' <<<"$proc")
  if [ "$(jq -r '.foreground.argv0 // empty' <<<"$proc")" = claude ]; then
    f="$blockdir/$(printf '%s' "$b" | tr -c 'A-Za-z0-9._-' _)"
    [ -r "$f" ] && cwds="$(cat "$f")"$'\n'"$cwds"
  fi
  while IFS= read -r cwd; do
    [ -n "$cwd" ] && [ -d "$cwd" ] || continue
    top=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
    [ -n "$top" ] && case "$roots" in *"$top"$'\n'*) ;; *) roots="$roots$top"$'\n' ;; esac
    if [ -z "$key" ]; then
      branch=$(git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null)
      key=$(issue_key "$branch")
    fi
  done <<<"$cwds"
  while IFS=$'\t' read -r port pid pname; do
    [ -n "$port" ] || continue
    dev_process "$pid" || continue
    add_port "$port" "$pid" "$pname"
  done < <(rex block call -b "$b" ports 2>/dev/null | jq -r '
    (.processes // []) as $ps
    | .ports[]? | select(.protocol == "tcp")
    | . as $p | [$p.port, $p.pid, (first($ps[] | select(.pid == $p.pid) | .name) // "")] | @tsv')
done

# Dev servers that outlived the terminal that started them (an agent's
# background `pnpm dev` after its session ended): no terminal of their own, so
# Rex can't tie them to a block. Kept when they run inside a repo of this tab.
if [ -n "$roots" ]; then
  listen=$(lsof -nP -iTCP -sTCP:LISTEN -Fpcn 2>/dev/null | awk '
    /^p/ { pid = substr($0, 2) } /^c/ { cmd = substr($0, 2) }
    /^n/ { n = substr($0, 2); sub(/.*:/, "", n); print pid "\t" n "\t" cmd }' | sort -u)
  while IFS=$'\t' read -r pid port pname; do
    [ -n "$port" ] || continue
    case "$seen" in *" $port "*) continue ;; esac
    [ "$(ps -o tty= -p "$pid" 2>/dev/null | tr -d ' ')" = "??" ] || continue
    pcwd=$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
    [ -n "$pcwd" ] || continue
    while IFS= read -r r; do
      [ -n "$r" ] || continue
      case "$pcwd/" in "$r"/*) add_port "$port" "$pid" "$pname"; break ;; esac
    done <<<"$roots"
  done <<<"$listen"
fi

issue=null
[ -n "$key" ] && issue=$("$here/linear.sh" issue "$key" 2>/dev/null)
[ -n "$issue" ] || issue=null
jq -cn --arg k "$key" --argjson d "$issue" --argjson p "$(jq -c 'sort_by(.port)' <<<"$ports")" \
  '{issue: (if $k == "" then null else {key: $k, data: $d} end), ports: $p}'

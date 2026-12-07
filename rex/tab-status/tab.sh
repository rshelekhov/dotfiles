#!/bin/bash
# What the Rex tab holding this panel is working on, as JSON:
#   {"issue": {"key": "ABC-123", "data": <linear.sh issue>}, "ports": [{"port": 3000, "name": "next"}]}
#
# issue: the Linear issue key (ABC-123) in the git branch of the tab's panes,
#        the focused pane first; ABC must be a team of a saved Linear workspace.
# ports: TCP ports the tab's programs listen on. Ports held by Claude Code or
#        by what it starts directly (MCP servers) are left out; a dev server an
#        agent starts through a shell is kept.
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
  for t in next vite astro remix nuxt storybook wrangler webpack expo uvicorn gunicorn rails django flask hugo jekyll; do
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

key=""; ports="[]"; seen=" "
for b in $blocks; do
  if [ -z "$key" ]; then
    cwd=$(rex block call -b "$b" process 2>/dev/null | jq -r '.foreground.cwd // .child.cwd // empty')
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
      branch=$(git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null)
      key=$(issue_key "$branch")
    fi
  fi
  while IFS=$'\t' read -r port pid pname; do
    [ -n "$port" ] || continue
    case "$seen" in *" $port "*) continue ;; esac
    dev_process "$pid" || continue
    seen="$seen$port "
    ports=$(jq -c --argjson p "$port" --arg n "$(server_name "$pid" "$pname")" '. + [{port: $p, name: $n}]' <<<"$ports")
  done < <(rex block call -b "$b" ports 2>/dev/null | jq -r '
    (.processes // []) as $ps
    | .ports[]? | select(.protocol == "tcp")
    | . as $p | [$p.port, $p.pid, (first($ps[] | select(.pid == $p.pid) | .name) // "")] | @tsv')
done

issue=null
[ -n "$key" ] && issue=$("$here/linear.sh" issue "$key" 2>/dev/null)
[ -n "$issue" ] || issue=null
jq -cn --arg k "$key" --argjson d "$issue" --argjson p "$(jq -c 'sort_by(.port)' <<<"$ports")" \
  '{issue: (if $k == "" then null else {key: $k, data: $d} end), ports: $p}'

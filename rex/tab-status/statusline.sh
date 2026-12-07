#!/bin/sh
# Claude Code statusLine for every claude account in accounts.sh (settings.json is shared).
#
# After every answer Claude Code passes the session's state on stdin, rate_limits
# included (5-hour and weekly used_percentage and resets_at). This
#   1. saves rate_limits per account (picked by CLAUDE_CONFIG_DIR, see
#      accounts.sh) to ~/.cache/tab-status/<name>.json for the Rex panel;
#   2. prints the status line:
#      10x · Opus 5.5 medium ⚡ · dotfiles:main · ctx 45% · cache 52m · 5h 44% · wk 41%
# It reads no login and makes no network calls.
#
#   "statusLine": { "type": "command", "refreshInterval": 60,
#     "command": "/Users/rs/.config/rex/tab-status/statusline.sh" }

input=$(cat)
here=$(cd "$(dirname "$0")" && pwd)
. "$here/accounts.sh"

dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
dir=${dir%/}
name=""
while read -r n t d; do
  [ -n "$n" ] && [ "$t" = claude ] || continue
  [ "${d%/}" = "$dir" ] && { name=$n; break; }
done <<ACC
$TAB_STATUS_ACCOUNTS
ACC
[ -n "$name" ] || name=$(basename "$dir" | tr -c 'A-Za-z0-9._-\n' _)

# 1. Cache for the panel. Failures here never break the status line.
(
  cache=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status
  rl=$(printf '%s' "$input" | jq -c '.rate_limits // empty | select(type == "object" and length > 0)')
  [ -n "$rl" ] || exit 0
  mkdir -p "$cache"
  f="$cache/$name.json"
  now=$(date +%s)
  # Claude Code repeats the last answer's numbers on every redraw, so the
  # update time moves only when the numbers change.
  updated=$now
  if [ -r "$f" ] && [ "$(jq -c '.rate_limits' "$f")" = "$rl" ]; then
    updated=$(jq -r '.updated_at // empty' "$f")
    [ -n "$updated" ] || updated=$now
  fi
  tmp=$(mktemp "$cache/.$name.XXXXXX") || exit 0
  if jq -n --argjson rl "$rl" --argjson u "$updated" --argjson s "$now" --arg d "$dir" \
      '{tool: "claude", config_dir: $d, updated_at: $u, seen_at: $s, rate_limits: $rl}' >"$tmp"; then
    mv "$tmp" "$f"
  else
    rm -f "$tmp"
  fi
) >/dev/null 2>&1

# 2. The status line.
# Folder and git branch. No optional locks, so this never blocks git commands an
# agent runs in the same repo. Only rev-parse and symbolic-ref: anything that
# compares file contents (status, diff-index, diff-files) runs the repo's own
# clean filters, i.e. commands from an untrusted repo's config. So no "dirty" mark.
cwd=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // empty' 2>/dev/null)
place=""; branch=""
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  export GIT_OPTIONAL_LOCKS=0
  top=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
  if [ -n "$top" ]; then
    place=$(basename "$top")
    branch=$(git -C "$cwd" symbolic-ref --short -q HEAD 2>/dev/null || git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
  else
    place=$(basename "$cwd")
  fi
fi

# Claude Code's working folder for the Rex panel of this tab (tab.sh): the
# process's own cwd is where claude was started, not where it works now.
if [ -n "$REX_BLOCK" ] && [ -n "$cwd" ]; then
  (
    d=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status/blocks
    mkdir -p "$d"
    f="$d/$(printf '%s' "$REX_BLOCK" | tr -c 'A-Za-z0-9._-' _)"
    [ "$(cat "$f" 2>/dev/null)" = "$cwd" ] || printf '%s' "$cwd" >"$f"
  ) >/dev/null 2>&1
fi

printf '%s' "$input" | jq -rj --arg acct "$name" --argjson now "$(date +%s)" \
    --arg place "$place" --arg branch "$branch" '
  def C($c; $s): "\u001b[\($c)m\($s)\u001b[0m";
  def pc($p): ($p | round) as $r
    | if $r >= 95 then C("31;1"; "\($r)%") elif $r >= 80 then C("33"; "\($r)%") else "\($r)%" end;
  def win($lbl; $w):
    if $w == null or $w.used_percentage == null then empty
    elif ($w.resets_at // 0) <= $now then C("2"; $lbl) + " 0%"
    else C("2"; $lbl) + " " + pc($w.used_percentage) end;
  # Prompt cache: minutes until it goes cold (yellow under 5), or "cold".
  def cache($c):
    if $c == null then empty
    elif ($c.warm != true) or (($c.expires_at // 0) <= $now) then C("2"; "cache") + " " + C("33"; "cold")
    else (($c.expires_at - $now) / 60 | floor) as $m
      | C("2"; "cache") + " " + (if $m < 5 then C("33"; "\($m)m") else "\($m)m" end) end;
  [ C("1"; $acct),
    ((.model.display_name // .model.id // empty)
      + (.effort.level // empty | " " + C("2"; .))
      + (if .fast_mode == true then " ⚡" else "" end)),
    (if $place == "" then empty
     elif $branch == "" then C("34"; $place)
     else C("34"; $place) + C("2"; ":") + C("35"; $branch) end),
    (.context_window.used_percentage // empty | C("2"; "ctx") + " " + pc(.)),
    cache(.prompt_cache),
    win("5h"; .rate_limits.five_hour?),
    win("wk"; .rate_limits.seven_day?)
  ] | join(C("2"; " · "))
' 2>/dev/null || printf '%s' "$name"

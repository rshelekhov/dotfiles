#!/bin/bash
# Codex limits for the Rex panel.
#
#   codex.sh NAME CODEX_HOME   refresh ~/.cache/tab-status/NAME.json when Codex
#                              was used since the last ask (at once with
#                              TAB_STATUS_FORCE=1, the panel's r key)
#
# Codex has no statusLine hook, so this asks Codex itself: `codex app-server`
# with its own login, method account/rateLimits/read (the numbers Codex shows
# in /status). Nothing else is read; no login or token passes through here.
# The cache has the shape statusline.sh writes for Claude Code:
#   {tool, config_dir, updated_at, seen_at,
#    rate_limits: {five_hour: {used_percentage, resets_at}, seven_day: {...}}}
# A window Codex doesn't report for the plan is left out.

name=$1 home=${2:-$HOME/.codex}
[ -n "$name" ] || { echo "usage: codex.sh NAME CODEX_HOME" >&2; exit 2; }
cache=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status
f="$cache/$name.json"
BUSY=300      # seconds between asks while Codex is in use
TIMEOUT=15    # seconds to wait for Codex

# The numbers change only when Codex is used, and Codex is used only on this
# Mac, so ask only after its own databases record thread activity. Reset
# times come with the numbers; the panel counts them down by itself.
last_used() { # newest thread activity, in seconds
  local db
  {
    for db in "$home"/state_*.sqlite; do
      [ -r "$db" ] && sqlite3 -readonly "file:$db?mode=ro" \
        'select max(updated_at_ms) / 1000 from threads;' 2>/dev/null
    done
    [ -r "$home/sqlite/codex.db" ] && sqlite3 -readonly "file:$home/sqlite/codex.db?mode=ro" \
      'select cast(max(source_updated_at) as integer) from local_thread_catalog;
       select max(observed_at_ms) / 1000 from active_chat_turns;' 2>/dev/null
  } | grep -E '^[0-9]+$' | sort -n | tail -1
}

mkdir -p "$cache"
now=$(date +%s)
if [ -z "$TAB_STATUS_FORCE" ]; then
  tried=$(jq -r '.tried_at // 0' "$f" 2>/dev/null); tried=${tried:-0}
  since=$((now - tried))
  used=$(last_used); used=${used:-0}
  # No cache yet: ask once. Then only after new activity.
  if [ -r "$f" ]; then
    [ "$used" -gt "$tried" ] && [ $since -ge $BUSY ] || exit 0
  fi
fi
command -v codex >/dev/null || exit 0

# One ask at a time per account (the panel of every tab calls this).
lock="$cache/.$name.codex.lock"
mkdir "$lock" 2>/dev/null || {
  # A lock left by a killed run is dropped after TIMEOUT.
  [ $((now - $(stat -f %m "$lock" 2>/dev/null || echo "$now"))) -gt $TIMEOUT ] || exit 0
  rm -rf "$lock"; mkdir "$lock" 2>/dev/null || exit 0
}
pid=""
trap 'rm -rf "$lock"; [ -n "$pid" ] && kill "$pid" 2>/dev/null' EXIT

# Talk to app-server over two FIFOs in the lock folder (bash 3.2 has no coproc).
mkfifo "$lock/in" "$lock/out" || exit 0
CODEX_HOME=$home codex app-server <"$lock/in" >"$lock/out" 2>/dev/null &
pid=$!
exec 3>"$lock/in" 4<"$lock/out"
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"tab-status","version":"1"}}}' \
  '{"jsonrpc":"2.0","method":"initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}' >&3
resp=""
end=$((SECONDS + TIMEOUT))
while [ $SECONDS -lt $end ] && IFS= read -r -t $((end - SECONDS)) line <&4; do
  case "$line" in *'"id":2'*) resp=$line; break ;; esac
done
exec 3>&- 4<&-

# Codex's windows by length: 5 hours and a week, as Claude Code names them.
rl=$(printf '%s' "$resp" | jq -c '
  .result.rateLimits // empty
  | [.primary, .secondary] | map(select(. != null and .usedPercent != null))
  | map({key: (if .windowDurationMins == 300 then "five_hour"
               elif .windowDurationMins == 10080 then "seven_day"
               else "w\(.windowDurationMins)" end),
         value: {used_percentage: .usedPercent, resets_at: .resetsAt}})
  | from_entries' 2>/dev/null)

tmp=$(mktemp "$cache/.$name.XXXXXX") || exit 0
if [ -n "$rl" ]; then
  # Live numbers: updated_at is when Codex answered, so the panel's "(1h ago)"
  # means Codex hasn't answered since.
  jq -n --argjson rl "$rl" --argjson u "$now" --argjson t "$now" --arg d "$home" \
    '{tool: "codex", config_dir: $d, updated_at: $u, seen_at: $t, tried_at: $t, rate_limits: $rl}' >"$tmp"
else
  # Keep the last numbers: the panel marks them with their age.
  jq -c --argjson t "$now" '.tried_at = $t' "$f" 2>/dev/null >"$tmp" ||
    jq -n --argjson t "$now" --arg d "$home" '{tool: "codex", config_dir: $d, tried_at: $t, rate_limits: null}' >"$tmp"
fi
mv "$tmp" "$f"

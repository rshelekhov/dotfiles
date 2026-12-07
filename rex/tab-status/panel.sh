#!/bin/bash
# Bottom panel of a Rex tab, one line per topic:
#   claude  5h 12% · 3h10m   week 33% · 3d 21h  │  10x  5h 0% · 4h50m   week 33% · 3d 21h
#   ABC-123  Add the inbox page · In Progress
#   localhost:3000 next  ·  localhost:5173 vite      (clickable, OSC 8 links)
#   r refresh · ⌘⇧L issue · ⌘⇧O :3000 · q close
#
# 1. Limits per account (accounts.sh), from ~/.cache/tab-status/<name>.json, which
#    statusline.sh fills for Claude Code and codex.sh for Codex. Numbers older
#    than STALE get "(2h ago)"; a window whose reset time has passed shows 0%.
# 2. The Linear issue in the git branch of this tab's panes (tab.sh, linear.sh).
# 3. Dev servers this tab's programs listen on (tab.sh).
#
# Usage: panel.sh [ABOVE_BLOCK_ID]   (lib.lua starts it)
# Keys: r re-read now, l open the issue, o open the first server, q close.

export LC_ALL=${LC_ALL:-en_US.UTF-8}
here=$(cd "$(dirname "$0")" && pwd)
cache=${XDG_CACHE_HOME:-$HOME/.cache}/tab-status
INTERVAL=10   # seconds between redraws
STALE=1800    # seconds after which limits are marked as old
WANT_ROWS=4
above=${1:-}
issue_url=""; server_url=""

accounts() {
  . "$here/accounts.sh"
  printf '%s\n' "$TAB_STATUS_ACCOUNTS" | while read -r n t d; do
    [ -n "$n" ] || continue
    # Codex has no statusLine: codex.sh asks it in the background after Codex
    # was used (at most every 5 min), never while it is idle; on r, wait for it.
    if [ "$t" = codex ]; then
      if [ -n "$TAB_STATUS_FORCE" ]; then "$here/codex.sh" "$n" "$d" >/dev/null 2>&1
      else ("$here/codex.sh" "$n" "$d" &) >/dev/null 2>&1; fi
    fi
    data=$(jq -c . "$cache/$n.json" 2>/dev/null) || data=null
    [ -n "$data" ] || data=null
    jq -cn --arg n "$n" --arg t "$t" --argjson d "$data" '{name: $n, tool: $t, d: $d}' 2>/dev/null
  done | jq -cs .
}

# Prints the panel's lines; the last one is "URLS<TAB>issue_url<TAB>server_url".
lines() {
  local tab; tab=$("$here/tab.sh" 2>/dev/null); [ -n "$tab" ] || tab='{}'
  jq -rn --argjson a "$(accounts)" --argjson tab "$tab" --argjson now "$(date +%s)" \
    --argjson width "${COLUMNS:-80}" --argjson stale "$STALE" '
    def C($c; $s): "\u001b[\($c)m\($s)\u001b[0m";
    def plain: gsub("\u001b\\[[0-9;]*m"; "") | gsub("\u001b]8;;[^\u001b]*\u001b\\\\"; "") | length;
    # Text from outside (Linear titles, process names) never reaches the
    # terminal with control characters: no escape sequences can be injected.
    def clean: tostring | gsub("[\u0000-\u001f\u007f-\u009f]"; "");
    # OSC 8 hyperlink: clickable in Rex.
    def link($url; $text): if $url == null or $url == "" then $text
      else "\u001b]8;;\($url)\u001b\\\($text)\u001b]8;;\u001b\\" end;
    def cut($n): if length > $n then .[0:($n - 1)] + "…" else . end;
    def left($s; $sp):
      if $s >= 86400 then "\($s / 86400 | floor)d\($sp)\($s % 86400 / 3600 | floor)h"
      else "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m" end;
    def ago($s):
      if $s < 3600 then "\($s / 60 | floor)m"
      elif $s < 86400 then "\($s / 3600 | floor)h"
      else "\($s / 86400 | floor)d" end;
    def win($w):
      if $w == null or $w.used_percentage == null then [null, null]
      elif ($w.resets_at // 0) <= $now then [0, null]
      else [($w.used_percentage | round), ($w.resets_at - $now)] end;
    def pc($p):
      if $p == null then C("2"; "—")
      elif $p >= 95 then C("31;1"; "\($p)%")
      elif $p >= 80 then C("33"; "\($p)%")
      else "\($p)%" end;
    def slot($lbl; $w; $tier):
      win($w) as [$p, $s]
      | C("2"; $lbl) + " " + pc($p)
        + (if $s == null then ""
           elif $tier == 0 then " " + C("2"; "·") + " " + C("36"; left($s; " "))
           else " " + C("36"; left($s; "")) end);
    # A window the account has none of (Codex plans without a 5-hour one) is left out.
    def has($w): $w != null and $w.used_percentage != null;
    def acct($x; $tier):
      $x.d as $d
      | C("1"; $x.name) + (if $tier == 2 then "" else " " + C("2"; $x.tool) end) as $n
      | if $d == null or $d.rate_limits == null then
          $n + " " + C("2"; (if $tier == 2 then "—" else "no data yet" end))
        else
          ($d.rate_limits) as $rl
          | ($now - ($d.updated_at // $now)) as $age
          | (if $age > $stale then
               " " + C("2;3"; (if $tier == 0 then "(\(ago($age)) ago)" else "(\(ago($age)))" end))
             else "" end) as $old
          | [["5h", "week", "wk", $rl.five_hour], ["week", "week", "wk", $rl.seven_day]]
            | map(select(has(.[3]))) as $ws
          | if ($ws | length) == 0 then $n + " " + C("2"; (if $tier == 2 then "—" else "no data yet" end))
            elif $tier == 0 then
              $n + "  " + ([$ws[] | slot(.[0]; .[3]; 0)] | join("   ")) + $old
            elif $tier == 1 then
              $n + " " + ([$ws[] | slot(.[2]; .[3]; 1)] | join("  ")) + $old
            else
              $n + " " + ([$ws[] | pc(win(.[3])[0])] | join(C("2"; "/")))
            end
        end;
    def limits:
      def render($tier; $sep): " " + ([$a[] | acct(.; $tier)] | join(C("2"; $sep)));
      [render(0; "  │  "), render(1; " │ "), render(2; " │ ")] as $t
      | (first($t[] | select(plain <= $width)) // $t[2]);

    # Linear issue of this tab.
    def state_color($t):
      {"started": "33", "completed": "32", "canceled": "2", "unstarted": "2", "backlog": "2", "triage": "35"}[$t] // "0";
    def issue_line:
      $tab.issue as $is
      | if $is == null then " " + C("2"; "no Linear issue in this tab'"'"'s branch")
        else
          ($is.data // {}) as $d | ($d.issue) as $i
          | ($i.url? // "" | clean | if startswith("https://linear.app/") then . else "" end) as $url
          | " " + link($url; C("1"; $is.key | clean)) + "  "
          + (if $i != null then
               ($i.state.name | clean) as $sname
               | (" · " + $sname) as $st
               | ($width - ($is.key | length) - 3 - ($st | length) - 12) as $room
               | ($i.title | clean | cut([$room, 10] | max))
                 + C("2"; " · ") + C(state_color($i.state.type); $sname)
                 + (if $d.error and ($now - ($d.fetched_at // $now)) > 1200
                    then " " + C("2;3"; "(\(ago($now - $d.fetched_at)) ago)") else "" end)
             elif $d.error == "nokey" then C("2"; "for the title: Command Palette → Linear: Set API Key")
             elif $d.error == "notfound" then C("2"; "not found in Linear")
             elif $d.error then C("2"; "Linear unreachable")
             else C("2"; "…") end)
        end;

    # Dev servers of this tab.
    def servers_line:
      ($tab.ports // []) as $p
      | if ($p | length) == 0 then " " + C("2"; "no dev servers in this tab")
        else " " + ([$p[] | link("http://localhost:\(.port)"; C("36;4"; "localhost:\(.port)")) + " " + C("2"; .name | clean | ascii_downcase)]
                     | join(C("2"; "  ·  "))) end;

    limits, issue_line, servers_line,
    "URLS\t\($tab.issue.data.issue.url // "" | clean | if startswith("https://linear.app/") then . else "" end)\t\(if ($tab.ports // []) | length > 0 then "http://localhost:\($tab.ports[0].port)" else "" end)"
  ' 2>/dev/null || printf ' \033[2mpanel: cannot read data\033[0m\nURLS\t\t\n'
}

# Size the panel to WANT_ROWS once per window size and line count: the ratio is
# relative to the whole tab, so work it out from this pane's share of it.
fitted=""
fit() {
  [ -n "$above" ] && [ -n "$REX_BLOCK" ] || return
  local rows=$LINES key
  key="$rows/$WANT_ROWS"
  [ "$rows" = "$WANT_ROWS" ] && { fitted="$key"; return; }
  [ "$fitted" = "$key" ] && return
  fitted="$key"
  local sid h ratio
  sid=$(rex whoami --json 2>/dev/null | jq -r '.session_id // empty') || return
  [ -n "$sid" ] || return
  h=$(rex api call session.view "{\"session_id\":\"$sid\"}" 2>/dev/null |
    jq -r --arg b "$REX_BLOCK" 'first(.. | objects | select(.block_id? == $b and (.rect? | type) == "array") | .rect[3]) // empty')
  [ -n "$h" ] || return
  ratio=$(jq -n --argjson r "$rows" --argjson h "$h" --argjson w "$WANT_ROWS" \
    '($r / $h) as $total | if $total <= $w then empty else 1 - ($w / $total) end')
  [ -n "$ratio" ] || return
  rex api call session.resize_pane "{\"session_id\":\"$sid\",\"direction\":\"vertical\",\"before_block_id\":\"$above\",\"after_block_id\":\"$REX_BLOCK\",\"ratio\":$ratio}" >/dev/null 2>&1
}

draw() {
  local size rows=() i last hint
  size=$(stty size 2>/dev/null) || size="1 80"
  LINES=${size% *}; COLUMNS=${size#* }
  mapfile -t rows < <(lines)
  last=${rows[${#rows[@]}-1]}
  unset 'rows[${#rows[@]}-1]'
  IFS=$'\t' read -r _ issue_url server_url <<<"$last"
  hint="r refresh"
  [ -n "$issue_url" ] && hint+=" · ⌘⇧L issue"
  [ -n "$server_url" ] && hint+=" · ⌘⇧O ${server_url#http://localhost}"
  hint+=" · q close"
  rows+=(" "$'\033[2m'"$hint"$'\033[0m')
  WANT_ROWS=${#rows[@]}   # fit() sizes the pane to these lines
  rows_drawn=$WANT_ROWS
  printf '\033[H\033[2J'
  for ((i = 0; i < ${#rows[@]} && i < LINES; i++)); do
    [ "$i" -gt 0 ] && printf '\n'
    printf '%s' "${rows[i]}"
  done
}

cleanup() { printf '\033[?25h\033[?7h'; stty echo 2>/dev/null; }
trap cleanup EXIT
trap 'exit 0' INT TERM HUP
trap ':' WINCH   # interrupts the read below, so a resize redraws at once
printf '\033[?25l\033[?7l'   # hide the cursor, no line wrap
stty -echo 2>/dev/null

# bash keeps this script's functions in memory: when panel.sh changes on disk,
# start the new version in place.
self="$here/$(basename "$0")"
version=$(stat -f %m "$self" 2>/dev/null)

sleep 0.3
draw; fit
while :; do
  [ "$(stat -f %m "$self" 2>/dev/null)" = "$version" ] || exec bash "$self" "$@"
  IFS= read -rsn1 -t "$INTERVAL" k
  case "$k" in
    q) exit 0 ;;
    r) # Show that it heard the key, then re-read everything, Linear and Codex included.
       printf '\033[%d;1H\033[2K \033[2mrefreshing…\033[0m' "$rows_drawn"
       TAB_STATUS_FORCE=1 draw; continue ;;
    l) [ -n "$issue_url" ] && open "$issue_url" ;;
    o) [ -n "$server_url" ] && open "$server_url" ;;
  esac
  draw
  # A resize changes LINES: refit once for the new size.
  [ "$LINES" != "$WANT_ROWS" ] && fit
done

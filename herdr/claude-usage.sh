#!/bin/sh
# Claude limits for the herdr tab bar (tab_bar_right), one group per account.
# Reads the herdr-agent-usage plugin cache, which the Claude Code statusLine fills.
# The plugin stamps each session with an account digest:
#   sha256(accountUuid \0 organizationUuid) from <CLAUDE_CONFIG_DIR>/.claude.json
# so we compute the same digest for every config dir below and name it.
# Usage: claude-usage.sh [LABEL] — with a label, print only that account's group.
# herdr cuts each tab_bar_right entry at 80 chars (MAX_STATUS_TEXT_CHARS), so
# config.toml has one entry per account; the first gets the "Claude" prefix,
# the last gets the trailing gap.
# Trailing "  ⠀" keeps a gap at the right edge: herdr trims whitespace, and
# U+2800 (braille blank) is not whitespace, so the spaces before it survive.
f="$HOME/.local/state/herdr/plugins/herdr-agent-usage/claude-statusline.json"
[ -r "$f" ] || exit 1

# label:config-file pairs, in display order
accounts="MAG:$HOME/.claude.json 10x:$HOME/.claude-10x/.claude.json"

names='{}'
for a in $accounts; do
  label=${a%%:*}; cfg=${a#*:}
  [ -r "$cfg" ] || continue
  ids=$(jq -r '.oauthAccount // empty | "\(.accountUuid // "")\t\(.organizationUuid // "")"' "$cfg" 2>/dev/null)
  uuid=$(printf '%s' "$ids" | cut -f1); org=$(printf '%s' "$ids" | cut -f2)
  [ -n "$uuid" ] || continue
  digest=$(printf '%s\0%s' "$uuid" "$org" | shasum -a 256 | cut -d' ' -f1)
  names=$(printf '%s' "$names" | jq -c --arg k "claude:$digest" --arg v "$label" '. + {($k): $v}')
done

only=${1:-}

exec jq -r --arg only "$only" --argjson now "$(date +%s)" --argjson names "$names" '
  def left: (. - $now) as $s
    | if $s <= 0 then "now"
      elif $s >= 86400 then "\($s / 86400 | floor)d \($s % 86400 / 3600 | floor)h"
      else "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m" end;
  def wlabel: {"five_hour": "5h", "weekly": "week", "monthly": "30d"}[.] // .;
  def fmt: [.[]? | "\(.kind | wlabel) \(.used_percent)% · \(.resets_at | left)"] | join("  ");
  . as $c
  | ($names | keys_unsorted) as $order
  # newest observed session per known account
  | [ ($c.session_accounts // {}) | to_entries[]
      | select($names[.value])
      | { acc: .value, sid: .key,
          at: ([($c.session_quota_observations[.key] // [])[]?.observed_at_unix] | max // 0) }
      | select(($c.session_windows[.sid] // []) | length > 0) ]
  | group_by(.acc) | map(max_by(.at))
  | sort_by(.acc as $a | $order | index($a))
  | if $only != "" then
      ([$names | to_entries[].value]) as $labels
      | map(select($names[.acc] == $only))
      | if length == 0 then empty else
          (if $only == $labels[0] then "Claude  " else "" end)
          + "\($only) \($c.session_windows[.[0].sid] | fmt)"
          + (if $only == $labels[-1] then "  ⠀" else "" end)
        end
    elif length == 0 then
      ($c.windows | fmt) as $w | if $w == "" then empty else "Claude  \($w)  ⠀" end
    else
      "Claude  " + (map("\($names[.acc]) \($c.session_windows[.sid] | fmt)") | join("  │  ")) + "  ⠀"
    end
' "$f"

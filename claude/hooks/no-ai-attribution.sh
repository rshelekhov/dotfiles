#!/bin/bash
# Blocks git commits, pushes of PR text and GitHub posts that mention Claude / Anthropic
# (Co-Authored-By trailers, "Generated with Claude Code"). Case-sensitive on purpose:
# lowercase paths such as /tmp/claude-501/... are not mentions.
input=$(cat)
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -z "$cmd" ] && exit 0

# Only commands that write commit messages or GitHub text.
# Read-only commands (gh pr view, git log | grep ...) are never blocked.
if ! printf '%s' "$cmd" | grep -Eq '(^|[;&|(]|&&) *git (commit|tag|notes)|gh (pr|issue) (create|edit|comment|review)|gh release (create|edit)|gh api .*(-f|-F|--field|--raw-field|--input)'; then
  exit 0
fi

pattern='Claude|Anthropic|noreply@anthropic\.com|claude\.com/claude-code|🤖 Generated with'
text="$cmd"
# Messages passed as files: -F/--file (git), --body-file/-F (gh).
for f in $(printf '%s' "$cmd" | grep -Eo '(--body-file|--file|-F)[ =]+[^ ;&|]+' | sed -E 's/^(--body-file|--file|-F)[ =]+//'); do
  f="${f%\"}"; f="${f#\"}"; f="${f%\'}"; f="${f#\'}"
  [ "$f" != "-" ] && [ -f "$f" ] && text="$text
$(cat "$f")"
done

if printf '%s' "$text" | grep -Eq "$pattern"; then
  echo "Blocked: the commit / PR / GitHub text mentions Claude or Anthropic (attribution line, 'Generated with', co-author). The user forbids any AI mention in git and GitHub text. Remove it and run again." >&2
  exit 2
fi
exit 0

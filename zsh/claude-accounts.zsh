# Two Claude Code accounts side by side.
#
# Each account is a CLAUDE_CONFIG_DIR: its own login, history and sessions.
#   ~/.claude      MadAppGang (default, plain `claude`)
#   ~/.claude-10x  10x — settings.json, CLAUDE.md, skills, hooks and plugins
#                  are symlinks to ~/.claude, so both accounts share them.
#
# Check who you are inside Claude Code with /status.

alias claude-10x='CLAUDE_CONFIG_DIR=$HOME/.claude-10x claude'

# Open a herdr workspace where every `claude` runs under the 10x account.
#   herdr-10x            -> workspace "10x" in ~/10x (10x repos live there)
#   herdr-10x janus      -> workspace "10x · janus" in ~/10x/janus
#   herdr-10x ~/some/dir -> workspace "10x · dir" in that directory
herdr-10x() {
  local dir="${1:-$HOME/10x}"
  [ -n "$1" ] && [ ! -d "$dir" ] && [ -d "$HOME/10x/$1" ] && dir="$HOME/10x/$1"
  dir="${dir:A}"
  local label="10x"
  [ -n "$1" ] && label="10x · ${dir:t}"
  herdr workspace create \
    --cwd "$dir" \
    --label "$label" \
    --env CLAUDE_CONFIG_DIR="$HOME/.claude-10x" \
    --focus
}

# Accounts shown by the Rex tab-status panel, in display order.
# One per line: NAME TOOL DIR
#   TOOL claude: DIR is the account's CLAUDE_CONFIG_DIR (plain `claude` uses
#                ~/.claude); statusline.sh fills its limits after every answer.
#   TOOL codex:  DIR is the account's CODEX_HOME (plain `codex` uses ~/.codex);
#                codex.sh asks `codex app-server` for its limits.
# To add an account, add a line here. Nothing else needs changing.
TAB_STATUS_ACCOUNTS="
Madappgang codex  $HOME/.codex
10x-labs   claude $HOME/.claude-10x
"

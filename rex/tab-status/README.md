# tab-status: Rex tab panel with Claude Code and Codex limits, Linear issue, dev servers

A strip along the bottom of every Rex tab, one line per topic:

```
 Madappgang codex  week 0% · 6d 23h  │  10x-labs claude  5h 58% · 3h11m   week 43% · 3d 19h
 ABC-123  Add the inbox page · In Progress
 localhost:3000 next  ·  localhost:5173 vite
 r refresh · ⌘⇧L issue · ⌘⇧O :3000 · q close
```

Rex keeps a pane at least 4 rows tall, whatever the split ratio, so each row has a job.

1. **Limits** of every account in `accounts.sh`, Claude Code or Codex: 5-hour and weekly use and time to
   reset. A window the plan doesn't have (Codex plans without a 5-hour one) is left out.
   80%+ yellow, 95%+ red. Numbers unchanged for 30 minutes get `(1h ago)`; a window whose reset time has
   passed shows `0%`. Narrow panes get `5h 58% 3h11m  wk 43% 3d19h`, then `58%/43%`.
2. **Linear issue** of this tab: the first `ABC-123` in the git branch of the tab's panes (focused pane first),
   with its title and state from Linear. Without a Linear key it shows only the key. The key is a link to the issue.
3. **Dev servers** this tab's programs listen on, as clickable `localhost:PORT` links (OSC 8). Ports held by Claude Code itself or by what it starts
   directly (MCP servers) are left out; a server an agent starts through a shell is shown.

## Where the data comes from

- **Claude Code limits**: after every answer Claude Code passes the session's `rate_limits` to its
  statusLine command; `statusline.sh` is that command and saves them to `~/.cache/tab-status/<name>.json`
  by `CLAUDE_CONFIG_DIR`. No login is read, nothing goes over the network. An account's numbers update only
  while it has a running session; until then the panel shows the last ones with their age.
- **Codex limits**: Codex has no statusLine, so `codex.sh` asks Codex itself: it starts `codex app-server`
  with that account's `CODEX_HOME` and calls `account/rateLimits/read` (what `/status` shows). It asks only
  after Codex's own databases in `CODEX_HOME` record thread activity since the last ask (at most every
  5 minutes), once when there is no cache yet, and at once on `r`. Never while Codex is idle: the numbers
  change only when it is used, and the panel counts down the reset times itself. Codex uses its own login; nothing of it passes through the script. Same
  cache file and shape; if Codex doesn't answer, the last numbers stay with their age.
- **Linear**: Linear's official GraphQL API with your personal API keys, one per Linear workspace, each in
  the macOS Keychain (service `tab-status-linear`, account = the workspace's URL key), saved by
  **Linear: Set API Key** (run it once per workspace). The issue's team key (`ABC` of `ABC-123`) picks the
  workspace: set-key records each workspace's teams in `~/.local/state/tab-status/linear-workspaces.json`
  (no secrets, kept out of this repo), and an unknown team key re-reads them. `LINEAR_API_KEY` is tried last.
  `linear.sh list` shows the saved workspaces. A key is never printed or put on a command line. Issues are cached in `~/.cache/tab-status/linear/` for 10 minutes; when Linear
  can't be reached the last title stays, marked with its age.
- **Dev servers and branches**: Rex's own API (`ports`, `process`) and `git` (no optional locks).

`statusline.sh` also prints Claude Code's status line:

```
10x-labs · Opus 5.5 medium ⚡ · dotfiles:main · ctx 45% · cache 52m · 5h 44% · wk 41%
```

account · model, effort, ⚡ in fast mode · repo:branch · context used ·
minutes until the prompt cache goes cold · 5-hour and weekly limits.

## Files

| File | What |
|---|---|
| `accounts.sh` | the accounts, `NAME TOOL DIR` per line (`claude` + `CLAUDE_CONFIG_DIR`, or `codex` + `CODEX_HOME`), in display order. Add an account here |
| `codex.sh` | asks `codex app-server` for a Codex account's limits, fills the same cache |
| `statusline.sh` | Claude Code statusLine: fills the limits cache, prints the status line |
| `panel.sh` | the strip (bash + jq), redraws every 10 s |
| `tab.sh` | this tab's Linear issue key and dev servers, as JSON |
| `linear.sh` | Linear keys per workspace (`set-key`, `list`, `forget-key`) and cached issue lookup |
| `lib.lua` | open/close the strip in a tab, send it keys (shared) |
| `tab-status.lua` | Rex actions, loaded from `init.lua` |
| `autoopen.lua` | opens the strip in every new tab (`rex.on("window_created")`, works only under `rex do`) |
| `com.rs.tab-status.plist` | LaunchAgent that keeps `autoopen.lua` running |

## Setup

```sh
D=~/github.com/dotfiles
ln -s $D/rex/tab-status ~/.config/rex/tab-status
```

1. In `~/.claude/settings.json`:

   ```json
   "statusLine": { "type": "command", "refreshInterval": 60,
     "command": "/Users/rs/.config/rex/tab-status/statusline.sh" }
   ```

   `settings.json` is shared by both accounts (`~/.claude-10x/settings.json` is a symlink), so this
   covers all of them. Installers that set their own statusLine (herdr-agent-usage, mcc) replace it.

2. In `init.lua` (already there in this repo):

   ```lua
   dofile(os.getenv("HOME") .. "/.config/rex/tab-status/tab-status.lua")
   rex.bind("cmd+shift+u", "tab_status")
   rex.bind("cmd+shift+l", "tab_open_issue")
   rex.bind("cmd+shift+o", "tab_open_server")
   ```

3. `rex config check && rex config reload`.

4. Strip in every new tab:

   ```sh
   cp $D/rex/tab-status/com.rs.tab-status.plist ~/Library/LaunchAgents/
   launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.rs.tab-status.plist
   ```

   Log: `~/Library/Logs/tab-status-autoopen.log`. Only new tabs get the strip; one you close stays closed.

5. Linear titles: Command Palette → **Linear: Set API Key** (or `~/.config/rex/tab-status/linear.sh set-key`),
   once per Linear workspace. Create each key in that workspace: Linear → Settings → Security & access →
   Personal API keys.

## Use

| Key | Does |
|---|---|
| `cmd+shift+u` | show or hide the strip in this tab (palette: **Tab Status Panel**) |
| `cmd+shift+l` | open this tab's Linear issue (palette: **Open This Tab's Linear Issue**) |
| `cmd+shift+o` | open this tab's first dev server (palette: **Open This Tab's Dev Server**) |
| `r` / `l` / `o` / `q` in the strip | refresh / open issue / open server / close |

`rex do tab_status_refresh` refreshes every strip in the session.

## Remove

```sh
# 1. statusLine back to the one before (herdr-agent-usage), from the backup
S=~/.claude/settings.json; t=$(mktemp)
jq --argjson s "$(jq .statusLine $S.bak-tab-status)" '.statusLine = $s' $S > $t && cat $t > $S && rm $t
# 2. drop the limits lines (dofile + 3 rex.bind) from rex/init.lua, then
rex config check && rex config reload
# 3. auto-open
launchctl bootout gui/$(id -u)/com.rs.tab-status; rm ~/Library/LaunchAgents/com.rs.tab-status.plist
# 4. Linear keys (all workspaces) and files
~/.config/rex/tab-status/linear.sh forget-key
rm ~/.config/rex/tab-status; rm -rf ~/.cache/tab-status ~/.local/state/tab-status
```

# Rex

`init.lua` is the Rex config (key bindings via `rex.bind` / `rex.unbind`).

| In the repo | Symlink |
|---|---|
| `rex/init.lua` | `~/.config/rex/init.lua` |
| `rex/tab-status/` | `~/.config/rex/tab-status` (tab status panel: agent limits, Linear issue, dev servers; see [tab-status/README.md](tab-status/README.md)) |

## Setup

```sh
D=~/github.com/dotfiles
mkdir -p ~/.config/rex
ln -sf $D/rex/init.lua ~/.config/rex/init.lua
rex config check   # should report path ~/.config/rex/init.lua, exists: yes
rex config reload  # apply changes to the running server
```

Rex reads `$REX_CONFIG` instead if that variable is set.

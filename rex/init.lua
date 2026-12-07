-- Rex config, migrated from Herdr and iTerm2.

-- Herdr (~/.config/herdr/config.toml), prefix ctrl+b
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })
rex.bind("ctrl+b>.", "session.next")                -- :61
rex.bind("ctrl+shift+j", "session.next")            -- :61
rex.bind("ctrl+b>,", "session.previous")            -- :62
rex.bind("ctrl+shift+k", "session.previous")        -- :62
rex.bind("ctrl+b>g", "session.switch")              -- :63
rex.bind("ctrl+shift+g", "session.switch")          -- :63
rex.bind("ctrl+b>b", "client.sidebar.toggle")       -- :64
rex.bind("ctrl+shift+b", "client.sidebar.toggle")   -- :64

-- iTerm2 (Default profile, Keyboard Map): single-key hex codes
rex.bind("ctrl+2", "pane.send_key", { key = "ctrl+shift+2" })  -- 0x32-0x40000 -> 0x00
rex.bind("ctrl+3", "pane.send_key", { key = "esc" })           -- 0x33-0x40000 -> 0x1b
rex.bind("ctrl+4", "pane.send_key", { key = "ctrl+\\" })       -- 0x34-0x40000 -> 0x1c
rex.bind("ctrl+5", "pane.send_key", { key = "ctrl+]" })        -- 0x35-0x40000 -> 0x1d
rex.bind("ctrl+6", "pane.send_key", { key = "ctrl+shift+6" })  -- 0x36-0x40000 -> 0x1e
rex.bind("ctrl+7", "pane.send_key", { key = "ctrl+shift+-" })  -- 0x37-0x40000 -> 0x1f
rex.bind("ctrl+8", "pane.send_key", { key = "backspace" })     -- 0x38-0x40000 -> 0x7f
rex.bind("ctrl+-", "pane.send_key", { key = "ctrl+shift+-" })  -- 0x2d-0x40000 -> 0x1f

-- Tab status panel: agent limits, Linear issue, dev servers (~/.config/rex/tab-status, see its README.md)
dofile(os.getenv("HOME") .. "/.config/rex/tab-status/tab-status.lua")
rex.bind("cmd+shift+u", "tab_status")
rex.bind("cmd+shift+l", "tab_open_issue")
rex.bind("cmd+shift+o", "tab_open_server")

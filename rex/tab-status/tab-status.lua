-- tab-status: a strip along the bottom of a Rex tab with the Claude Code limits
-- of every account (accounts.sh), the Linear issue of the tab's branch and the
-- tab's dev servers. See README.md.
--
-- Load it from init.lua and bind a key:
--
--   dofile(os.getenv("HOME") .. "/.config/rex/tab-status/tab-status.lua")
--   rex.bind("cmd+shift+u", "tab_status")
--
-- tab_status opens the strip in the focused tab, or closes it when the tab
-- has one. tab_status_refresh makes every open strip re-read its data now.
-- tab_open_issue / tab_open_server open the tab's Linear issue / dev server.
-- linear_set_key asks for the Linear API key (saved in the Keychain).
-- New tabs get the strip from autoopen.lua (see README.md).

local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/[^/]*$") or "."
local L = dofile(here .. "/lib.lua")

local function toggle(ctx)
  local view = L.view(ctx.session_id)
  local window = L.window_by_block(view, ctx.block_id)
  if not window then error("tab-status: no window holds the focused block") end
  local closed = L.close(ctx.session_id, window)
  if closed > 0 then return { closed = closed } end
  return { opened = L.open(ctx.session_id, window, ctx.block_id) }
end

local function refresh(ctx)
  local n = 0
  for _, window in ipairs(L.view(ctx.session_id).windows or {}) do
    n = n + L.send(ctx.session_id, window, "r")
  end
  return { refreshed = n }
end

-- Press `key` in the strip of the focused tab.
local function press(key)
  return function(ctx)
    local window = L.window_by_block(L.view(ctx.session_id), ctx.block_id)
    if not window then return { sent = 0 } end
    return { sent = L.send(ctx.session_id, window, key) }
  end
end

rex.action({
  name = "tab_status",
  title = "Tab Status Panel",
  description = "Show or hide this tab's status strip: agent limits, Linear issue, dev servers.",
  category = "Claude",
  keywords = "tab status claude usage limit quota linear dev server",
  run = toggle,
})

rex.action({
  name = "tab_open_issue",
  title = "Open This Tab's Linear Issue",
  description = "Open the Linear issue of this tab's git branch in the browser.",
  category = "Linear",
  keywords = "linear issue open browser branch",
  run = press("l"),
})

rex.action({
  name = "tab_open_server",
  title = "Open This Tab's Dev Server",
  description = "Open the first dev server this tab listens on in the browser.",
  category = "Claude",
  keywords = "dev server port localhost open browser",
  run = press("o"),
})

rex.action({
  name = "linear_set_key",
  title = "Linear: Set API Key",
  description = "Save your Linear personal API key in the Keychain for the panel's issue titles.",
  category = "Linear",
  keywords = "linear api key token setup",
  run = function(ctx) return { opened = L.linear_set_key(ctx.session_id, ctx.block_id) } end,
})

rex.action({
  name = "tab_status_refresh",
  title = "Tab Status: Refresh",
  description = "Make the open tab status panels in this session re-read their data now.",
  category = "Claude",
  keywords = "claude usage limit refresh",
  run = refresh,
})

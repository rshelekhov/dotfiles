-- Opens the Claude limits strip in every new Rex tab, in every session.
-- rex.on works only in scripts run with `rex do`, not in init.lua, so this runs
-- in the background (launchd, see com.rs.tab-status.plist):
--
--   rex do ~/.config/rex/tab-status/autoopen.lua --all
--
-- Only new tabs get a strip: closing one (q, or the key) keeps it closed.

local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/[^/]*$") or "."
local L = dofile(here .. "/lib.lua")

-- Open the strip in `window_id` (or in every window of the session when nil)
-- unless it already has one. A brand-new window may have no blocks yet.
local function ensure(session_id, window_id, tries)
  local ok, err = pcall(function()
    local view = L.view(session_id)
    local windows = {}
    if window_id then
      local w = L.window_by_id(view, window_id)
      if w then windows = { w } end
    else
      windows = view.windows or {}
    end
    local pending = window_id and #windows == 0
    for _, w in ipairs(windows) do
      if #L.blocks(w) == 0 then
        pending = true
      elseif #L.panels(w) == 0 then
        L.open(session_id, w)
      end
    end
    if pending and tries > 0 then
      rex.after(0.3, function() ensure(session_id, window_id, tries - 1) end)
    end
  end)
  if not ok then print("tab-status autoopen: " .. tostring(err)) end
end

rex.on("window_created", function(ctx, ev)
  ensure(ctx.session_id, ev.window_id, 5)
end)

rex.on("session_created", function(_, ev)
  local s = ev.session and ev.session.session_id
  if s then ensure(s, nil, 5) end
end)

print("tab-status autoopen: watching for new tabs")

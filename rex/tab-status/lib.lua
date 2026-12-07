-- Shared by tab-status.lua (actions, loaded from init.lua) and autoopen.lua
-- (opens the strip in every new tab, run with `rex do`).

local M = {}

M.LABEL = "tab-status"
local TERMINAL = "com.superlogical.terminal.shell"

local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/[^/]*$") or "."
local PANEL = here .. "/panel.sh"

function M.blocks(window)
  local blocks = {}
  for _, layer in ipairs(window.layers or {}) do
    for _, block in ipairs(layer.blocks or {}) do table.insert(blocks, block) end
  end
  return blocks
end

function M.view(session_id)
  return rex.call("session.view", { session_id = session_id })
end

function M.window_by_block(view, block_id)
  for _, window in ipairs(view.windows or {}) do
    for _, block in ipairs(M.blocks(window)) do
      if block.block_id == block_id then return window end
    end
  end
  return nil
end

function M.window_by_id(view, window_id)
  for _, window in ipairs(view.windows or {}) do
    if window.window_id == window_id then return window end
  end
  return nil
end

-- The strip blocks in `window`.
function M.panels(window)
  local found = {}
  for _, block in ipairs(M.blocks(window)) do
    if block.label == M.LABEL then table.insert(found, block.block_id) end
  end
  return found
end

-- The tiled layer's root (so the strip spans the whole tab) and a block in it.
local function tiled(window)
  for _, layer in ipairs(window.layers or {}) do
    if layer.kind == "tiled" and layer.layout then
      local node = layer.layout
      local root = (node.split and node.split.split_id) or node.block_id
      local first = layer.blocks and layer.blocks[1] and layer.blocks[1].block_id
      return root, first
    end
  end
  return nil, nil
end

-- Open the strip along the bottom of `window`. `above` is a block above it
-- (panel.sh needs one to shrink itself); defaults to the window's focused block.
function M.open(session_id, window, above)
  local root, first = tiled(window)
  above = above or window.focused_block_id or first
  if not (root and above) then return nil end
  local opened = rex.call("session.new_split", {
    session_id = session_id,
    anchor_id = root,
    direction = "vertical",
    side = "after",
    ratio = 0.9, -- panel.sh then shrinks itself
    focus = false,
    layout = { block = { flavor = TERMINAL, label = M.LABEL,
      options = { command = { "bash", PANEL, above }, cwd = "" } } },
  })
  return opened.block_ids and opened.block_ids[1]
end

-- Type `text` into the strips of `window` (panel.sh reads single keys).
function M.send(session_id, window, text)
  local n = 0
  for _, id in ipairs(M.panels(window)) do
    rex.call("block.event", { session_id = session_id, block_id = id,
      event = { type = "paste", payload = { text = text } } })
    n = n + 1
  end
  return n
end

-- Run `linear.sh set-key` in a small pane under `block_id`, focused, so the
-- key is typed into a terminal (hidden) and never passes through Rex.
function M.linear_set_key(session_id, block_id)
  local opened = rex.call("session.new_split", {
    session_id = session_id,
    anchor_id = block_id,
    direction = "vertical",
    side = "after",
    ratio = 0.7,
    focus = true,
    layout = { block = { flavor = TERMINAL, label = "linear-key",
      options = { command = { "bash", here .. "/linear.sh", "set-key" }, cwd = "" } } },
  })
  return opened.block_ids and opened.block_ids[1]
end

function M.close(session_id, window)
  local n = 0
  for _, id in ipairs(M.panels(window)) do
    rex.call("block.close", { session_id = session_id, block_id = id })
    n = n + 1
  end
  return n
end

return M

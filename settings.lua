-- settings.lua
-- AtomOS Settings screen for OpenComputers / GPU terminal UI
--
-- Expected usage from apps.lua:
--   local settings = require("settings")
--   actions[3] = function() return settings() end
--
-- Returns:
--   true/nil  -> keep GUI running and return to home
--   false     -> caller may exit the whole GUI

local component = require("component")
local event     = require("event")
local term      = require("term")
local keyboard  = require("keyboard")
local filesystem = require("filesystem")
local gpu       = component.gpu

local K = keyboard.keys

-- ── Colors ────────────────────────────────────────────────────
local BG      = 0x0A0E1A
local PANEL   = 0x0F1628
local BORDER  = 0x1E3A5F
local ACCENT  = 0x00D4FF
local ADIM    = 0x007A99
local TITLE   = 0x00FFCC
local TGLOW   = 0x004433
local BTN_BG  = 0x111E33
local BTN_SEL = 0x003355
local BBORD   = 0x1A3A5C
local BSELA   = 0x00AADD
local TEXT    = 0xCCE8FF
local TDIM    = 0x4A6A8A
local TSEL    = 0xFFFFFF
local WARN    = 0xFFCC66
local BAD     = 0xFF6677

-- ── Helpers ───────────────────────────────────────────────────
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function padTo(s, w)
  local p = w - #s
  return p > 0 and (s .. string.rep(" ", p)) or string.sub(s, 1, w)
end

local function centeredX(w, text)
  return math.floor((w - #text) / 2) + 1
end

local function keyIs(code, ...)
  for i = 1, select("#", ...) do
    if code == select(i, ...) then return true end
  end
  return false
end

-- ── Runtime state ─────────────────────────────────────────────
local settings = {
  sound   = "Enabled",
  shell   = "Default",
  boot    = "Home GUI",
}

-- ── Config persistence ──────────────────────────────────────
local CONFIG_PATH = "/home/.atomos_config"

local function loadConfig()
  if filesystem.exists(CONFIG_PATH) then
    local f = io.open(CONFIG_PATH, "r")
    if f then
      for line in f:lines() do
        local k, v = line:match("^(%w+)%s*=%s*(.+)$")
        if k and v then
          settings[k] = v
        end
      end
      f:close()
    end
  end
end

local function saveConfig()
  local f = io.open(CONFIG_PATH, "w")
  if f then
    f:write("sound=" .. settings.sound .. "\n")
    f:write("shell=" .. settings.shell .. "\n")
    f:write("boot=" .. settings.boot .. "\n")
    f:close()
  end
end

loadConfig()

local menuItems = {
  { label = "Sound",        valueFn = function() return settings.sound end,   action = "toggle_sound" },
  { label = "Shell",        valueFn = function() return settings.shell end,   action = "cycle_shell" },
  { label = "Boot target",  valueFn = function() return settings.boot end,    action = "cycle_boot" },
  { label = "Reset defaults", valueFn = function() return "Restore defaults" end, action = "reset" },
}

local function applyAction(action)
  if action == "toggle_sound" then
    settings.sound = (settings.sound == "Enabled") and "Muted" or "Enabled"

  elseif action == "cycle_shell" then
    if settings.shell == "Default" then
      settings.shell = "Safe mode"
    elseif settings.shell == "Safe mode" then
      settings.shell = "Default"
    else
      settings.shell = "Default"
    end

  elseif action == "cycle_boot" then
    if settings.boot == "Home GUI" then
      settings.boot = "Terminal"
    elseif settings.boot == "Terminal" then
      settings.boot = "Diagnostics"
    else
      settings.boot = "Home GUI"
    end
    saveConfig()

  elseif action == "reset" then
    settings.sound   = "Enabled"
    settings.shell   = "Default"
    settings.boot    = "Home GUI"
    saveConfig()

  elseif action == "back" then
    return "back"
  end

  return nil
end

-- ── Screen setup ──────────────────────────────────────────────
local W, H = gpu.getResolution()
W = math.max(W, 80)
H = math.max(H, 25)
gpu.setResolution(W, H)

local BW = 60
local BX = math.floor((W - BW) / 2) + 1
local TOP = 9
local ITEM_H = 3
local STEP = 4
local N = #menuItems
local selected = 1

local BTN_TOP = "+" .. string.rep("-", BW - 2) .. "+"
local function buildLine(label, value, isSelected)
  local inner = BW - 2
  local left = isSelected and "> " or "  "
  local s = left .. label
  local spacer = inner - #s - #value
  if spacer < 1 then spacer = 1 end
  local line = "|" .. padTo(s .. string.rep(" ", spacer) .. value, inner) .. "|"
  return line
end

local normalLines = {}
local selectedLines = {}
for i = 1, N do
  normalLines[i] = buildLine(menuItems[i].label, menuItems[i].valueFn(), false)
  selectedLines[i] = buildLine(menuItems[i].label, menuItems[i].valueFn(), true)
end

local function refreshItemCache(i)
  normalLines[i] = buildLine(menuItems[i].label, menuItems[i].valueFn(), false)
  selectedLines[i] = buildLine(menuItems[i].label, menuItems[i].valueFn(), true)
end

-- ── Drawing ──────────────────────────────────────────────────
local function drawStatic()
  gpu.setBackground(BG)
  gpu.fill(1, 1, W, H, " ")

  gpu.setBackground(PANEL)
  gpu.fill(1, 1, W, 7, " ")
  gpu.setForeground(BORDER)
  gpu.set(1, 1, "#" .. string.rep("=", W - 2) .. "#")
  gpu.set(1, 7, "#" .. string.rep("=", W - 2) .. "#")
  for r = 2, 6 do
    gpu.set(1, r, "|")
    gpu.set(W, r, "|")
  end

  local titleStr = "   AtomOS Settings   "
  gpu.setForeground(TITLE)
  gpu.setBackground(TGLOW)
  gpu.set(centeredX(W, titleStr), 3, titleStr)

  local tag = "      Configure the system      "
  gpu.setForeground(ADIM)
  gpu.setBackground(PANEL)
  gpu.set(centeredX(W, tag), 5, tag)

  local lbl = "-- SYSTEM SETTINGS --"
  gpu.setForeground(ADIM)
  gpu.setBackground(BG)
  gpu.set(centeredX(W, lbl), 8, lbl)

  gpu.setBackground(PANEL)
  gpu.fill(1, H - 2, W, 3, " ")
  gpu.setForeground(BORDER)
  gpu.set(1, H - 2, "+" .. string.rep("-", W - 2) .. "+")
  gpu.set(1, H,     "+" .. string.rep("-", W - 2) .. "+")
  gpu.setForeground(ADIM)
  local hint = "  [W/UP] Move Up    [S/DOWN] Move Down    [ENTER] Change    [Q] Back  "
  gpu.set(centeredX(W, hint), H - 1, hint)
end

local function drawItem(i, isSel)
  local y = TOP + (i - 1) * STEP
  if isSel then
    gpu.setForeground(BSELA)
    gpu.setBackground(BTN_SEL)
    gpu.set(BX, y, BTN_TOP)
    gpu.set(BX, y + 2, BTN_TOP)
    gpu.setForeground(TSEL)
    gpu.set(BX, y + 1, selectedLines[i])
    gpu.setForeground(ACCENT)
    gpu.setBackground(ACCENT)
    gpu.set(BX, y + 1, " ")
  else
    gpu.setForeground(BBORD)
    gpu.setBackground(BTN_BG)
    gpu.set(BX, y, BTN_TOP)
    gpu.set(BX, y + 2, BTN_TOP)
    gpu.setForeground(TEXT)
    gpu.set(BX, y + 1, normalLines[i])
  end
end

local function drawAll()
  for i = 1, N do
    drawItem(i, i == selected)
  end
end

local function flashSelected()
  -- no-op
end

local function redrawSelection(prev)
  drawItem(prev, false)
  drawItem(selected, true)
end

-- ── App entry ────────────────────────────────────────────────
local function run()
  term.setCursorBlink(false)
  drawStatic()
  drawAll()

  while true do
    local _, _, _, code = event.pull("key_down")

    if keyIs(code, K.w, K.up) then
      local prev = selected
      selected = selected - 1
      if selected < 1 then selected = N end
      redrawSelection(prev)

    elseif keyIs(code, K.s, K.down) then
      local prev = selected
      selected = selected + 1
      if selected > N then selected = 1 end
      redrawSelection(prev)

    elseif code == K.enter then
      flashSelected()
      local action = menuItems[selected].action
      local result = applyAction(action)

      if result == "back" then
        gpu.setBackground(BG)
        gpu.fill(1, 1, W, H, " ")
        return true
      end

      for i = 1, N do refreshItemCache(i) end
      drawStatic()
      drawAll()

    elseif code == K.escape or code == K.q or code == K.backspace then
      gpu.setBackground(BG)
      gpu.fill(1, 1, W, H, " ")
      return true
    end
  end
end

return run

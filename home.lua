local package = require("package")
package.path = package.path .. ";/home/?.lua"

local component = require("component")
local event     = require("event")
local term      = require("term")
local keyboard  = require("keyboard")
local gpu       = component.gpu
local apps      = require("apps")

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
local STATUS  = 0x00FF88

local W, H = gpu.getResolution()
W = math.max(W, 80)
H = math.max(H, 25)
gpu.setResolution(W, H)

local items = {
  { icon = "[ >> ]", label = "File Manager", sub = "Browse your file system" },
  { icon = "[ ## ]", label = "Settings",     sub = "Configure AtomOS"       },
  { icon = "[ ** ]", label = "Network",      sub = "Wireless & LAN config" },
  { icon = "[ ?? ]", label = "System Info",  sub = "Hardware & OS details" },
  { icon = "[ AI ]", label = "Assistant",    sub = "AI Chat with DeepSeek"  },
  { icon = "[ !! ]", label = "Power",        sub = "Shutdown or reboot"    },
}
local N = #items
local selected = 1

local BW     = 54
local BH     = 3
local BX     = math.floor((W - BW) / 2) + 1
local STARTY = 9
local STEP   = BH + 1

local function padTo(s, w)
  local p = w - #s
  return p > 0 and (s .. string.rep(" ", p)) or string.sub(s, 1, w)
end

local BTOP = "+" .. string.rep("-", BW - 2) .. "+"

local btnNorm = {}
local btnSel  = {}

for i = 1, N do
  local it    = items[i]
  local inner = BW - 2
  local lnorm = "  " .. it.icon .. "  " .. it.label
  local lsel  = "> " .. it.icon .. "  " .. it.label
  local sub   = it.sub
  local gap   = inner - #lnorm - #sub
  if gap < 1 then gap = 1 end
  local sp = string.rep(" ", gap)
  btnNorm[i] = "|" .. string.sub(padTo(lnorm .. sp .. sub, inner), 1, inner) .. "|"
  btnSel[i]  = "|" .. string.sub(padTo(lsel  .. sp .. sub, inner), 1, inner) .. "|"
end

local keyStr = "  [W/UP] Move Up    [S/DOWN] Move Down    [ENTER] Select  "
local FLINE  = "+" .. string.rep("-", W - 2) .. "+"

local function drawStatic()
  gpu.setBackground(BG)
  gpu.fill(1, 1, W, H, " ")
  gpu.setBackground(PANEL)
  gpu.fill(1, 1, W, 7, " ")
  gpu.setForeground(BORDER)
  gpu.setBackground(PANEL)
  gpu.set(1, 1, "#" .. string.rep("=", W - 2) .. "#")
  gpu.set(1, 7, "#" .. string.rep("=", W - 2) .. "#")
  for r = 2, 6 do
    gpu.set(1, r, "|")
    gpu.set(W, r, "|")
  end
  local titleStr = "   AtomOS   "
  gpu.setForeground(TITLE)
  gpu.setBackground(TGLOW)
  gpu.set(math.floor((W - #titleStr) / 2) + 1, 3, titleStr)
  local tag = "       Made by gio       "
  gpu.setForeground(ADIM)
  gpu.setBackground(PANEL)
  gpu.set(math.floor((W - #tag) / 2) + 1, 5, tag)
  gpu.setForeground(STATUS)
  gpu.setBackground(PANEL)
  gpu.set(W - 14, 2, "")
  gpu.setForeground(TDIM)
  gpu.set(W - 14, 3, "")
  gpu.set(W - 14, 4, "")
  local lbl = "-- APPLICATIONS --"
  gpu.setForeground(ADIM)
  gpu.setBackground(BG)
  gpu.set(math.floor((W - #lbl) / 2) + 1, 8, lbl)
  gpu.setBackground(PANEL)
  gpu.fill(1, H - 2, W, 3, " ")
  gpu.setForeground(BORDER)
  gpu.setBackground(PANEL)
  gpu.set(1, H - 2, FLINE)
  gpu.set(1, H,     FLINE)
  gpu.setForeground(ADIM)
  gpu.set(math.floor((W - #keyStr) / 2) + 1, H - 1, keyStr)
end

local function drawButton(i, isSel)
  local by = STARTY + (i - 1) * STEP
  if isSel then
    gpu.setForeground(BSELA)
    gpu.setBackground(BTN_SEL)
    gpu.set(BX, by,     BTOP)
    gpu.set(BX, by + 2, BTOP)
    gpu.setForeground(TSEL)
    gpu.set(BX, by + 1, btnSel[i])
    gpu.setForeground(ACCENT)
    gpu.setBackground(ACCENT)
    gpu.set(BX, by + 1, " ")
  else
    gpu.setForeground(BBORD)
    gpu.setBackground(BTN_BG)
    gpu.set(BX, by,     BTOP)
    gpu.set(BX, by + 2, BTOP)
    gpu.setForeground(TEXT)
    gpu.set(BX, by + 1, btnNorm[i])
  end
end

local function drawAllButtons()
  for i = 1, N do drawButton(i, i == selected) end
end

local function flashSelect()
  -- no-op: removed obnoxious cyan flash
end

term.setCursorBlink(false)
drawStatic()
drawAllButtons()

local K = keyboard.keys

while true do
  local _, _, _, code = event.pull("key_down")
  if code == K.w or code == K.up then
    local prev = selected
    selected = selected - 1
    if selected < 1 then selected = N end
    drawButton(prev, false)
    drawButton(selected, true)
  elseif code == K.s or code == K.down then
    local prev = selected
    selected = selected + 1
    if selected > N then selected = 1 end
    drawButton(prev, false)
    drawButton(selected, true)
  elseif code == K.enter then
    flashSelect()
    local action = apps.actions[selected]
    if action then
      local keepRunning = action()
      if keepRunning == false then break end
    end
    W, H = gpu.getResolution()
    gpu.setResolution(W, H)
    term.setCursorBlink(false)
    drawStatic()
    drawAllButtons()
  end
end

local package = require("package")
package.path = package.path .. ";/home/?.lua"

local component = require("component")
local term      = require("term")
local os        = require("os")

local M = {}

-- =========================
-- Splash screen helper
-- =========================
local function splash(title, body, pause)
  local gpu = component.gpu
  local W, H = gpu.getResolution()

  gpu.setBackground(0x0A0E1A)
  gpu.fill(1, 1, W, H, " ")

  gpu.setForeground(0x00D4FF)
  gpu.set(math.floor((W - #title) / 2) + 1, math.floor(H / 2) - 1, title)

  if body then
    gpu.setForeground(0x4A6A8A)
    gpu.set(math.floor((W - #body) / 2) + 1, math.floor(H / 2) + 1, body)
  end

  os.sleep(pause or 0.5)
end

-- =========================
-- File Manager
-- =========================
function M.fileManager()
  term.clear()

  local ok, fileman = pcall(require, "fileman")
  if not ok then
    splash("File Manager", "fileman.lua missing!", 2)
    return true
  end

  local success, err = pcall(fileman.run)
  if not success then
    splash("File Manager Error", tostring(err), 2)
  end

  return true
end

-- =========================
-- Settings
-- =========================
function M.settings()
  term.clear()

  local ok, settings = pcall(require, "settings")
  if not ok or type(settings) ~= "function" then
    splash("Settings", "Failed to load settings.lua", 2)
    return true
  end

  local success, err = pcall(settings)
  if not success then
    splash("Settings Error", tostring(err), 2)
  end

  return true
end

-- =========================
-- Network (external file)
-- =========================
function M.network()
  term.clear()

  local ok, net = pcall(require, "network")
  if not ok then
    splash("Network", "network.lua missing!", 2)
    return true
  end

  local success, err = pcall(net.run)
  if not success then
    splash("Network Error", tostring(err), 2)
  end

  return true
end

-- =========================
-- System Info (external file)
-- =========================
function M.systemInfo()
  term.clear()

  local ok, sys = pcall(require, "sysinfo")
  if not ok then
    splash("System Info", "sysinfo.lua missing!", 2)
    return true
  end

  local success, err = pcall(sys.run)
  if not success then
    splash("System Info Error", tostring(err), 2)
  end

  return true
end

-- =========================
-- Assistant (AI Chat)
-- =========================
function M.assistant()
  term.clear()

  local ok, assistant = pcall(require, "assistant")
  if not ok then
    splash("Assistant Error", "require: " .. tostring(assistant), 3)
    return true
  end

  local success, err = pcall(assistant.run)
  if not success then
    splash("Assistant Error", tostring(err), 3)
  end

  return true
end

-- =========================
-- Power Menu
-- =========================
function M.power()
  local gpu   = component.gpu
  local event = require("event")
  local kb    = require("keyboard")

  local W, H = gpu.getResolution()

  local opts   = { "Shutdown", "Reboot", "Cancel" }
  local choice = 1
  local NO     = #opts

  local function drawPower()
    gpu.setBackground(0x0A0E1A)
    gpu.fill(1, 1, W, H, " ")

    gpu.setForeground(0xFF4444)
    local t = "-- Power Options --"
    gpu.set(math.floor((W - #t) / 2) + 1, math.floor(H / 2) - NO - 1, t)

    for i, v in ipairs(opts) do
      local y = math.floor(H / 2) - NO + i
      local x = math.floor((W - 20) / 2) + 1

      if i == choice then
        gpu.setBackground(0x330000)
        gpu.setForeground(0xFF4444)
        gpu.fill(x - 2, y, 24, 1, " ")
        gpu.set(x, y, "> " .. v)
      else
        gpu.setBackground(0x0A0E1A)
        gpu.setForeground(0x4A6A8A)
        gpu.fill(x - 2, y, 24, 1, " ")
        gpu.set(x, y, "  " .. v)
      end
    end

    gpu.setBackground(0x0A0E1A)
  end

  drawPower()

  while true do
    local _, _, _, code = event.pull("key_down")

    if code == kb.keys.w or code == kb.keys.up then
      choice = choice - 1
      if choice < 1 then choice = NO end
      drawPower()

    elseif code == kb.keys.s or code == kb.keys.down then
      choice = choice + 1
      if choice > NO then choice = 1 end
      drawPower()

    elseif code == kb.keys.enter then
      if opts[choice] == "Shutdown" then
        splash("Shutting down...", "Goodbye.", 1)
        require("computer").shutdown()

      elseif opts[choice] == "Reboot" then
        splash("Rebooting...", "See you soon.", 1)
        require("computer").shutdown(true)

      else
        return true
      end

    elseif code == kb.keys.q then
      return true
    end
  end
end

-- =========================
-- App Actions List
-- =========================
M.actions = {
  M.fileManager,
  M.settings,
  M.network,
  M.systemInfo,
  M.assistant,
  M.power,
}

return M

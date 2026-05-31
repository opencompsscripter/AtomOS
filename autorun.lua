-- AtomOS Autorun
local package = require("package")
package.path = package.path .. ";/home/?.lua"
local fs = require("filesystem")
local computer = require("computer")
local term = require("term")
local component = require("component")
local gpu = component.gpu

local CONFIG_PATH = "/home/.atomos_config"

local function readConfig(key, default)
  if not fs.exists(CONFIG_PATH) then return default end
  local f = io.open(CONFIG_PATH, "r")
  if not f then return default end
  for line in f:lines() do
    local k, v = line:match("^(%w+)%s*=%s*(.+)$")
    if k == key then f:close(); return v end
  end
  f:close()
  return default
end

local boot  = readConfig("boot",  "Home GUI")
local shell = readConfig("shell", "Default")

-- ==============================================================
-- Safe Mode
-- ==============================================================
if shell == "Safe mode" then
  if gpu then
    local W, H = gpu.getResolution()
    gpu.setBackground(0x0A0E1A)
    gpu.fill(1, 1, W, H, " ")
    gpu.setForeground(0xFFCC66)
    gpu.setBackground(0x332200)
    gpu.fill(1, 1, W, 3, " ")
    local title = "  !! AtomOS Safe Mode  "
    gpu.setForeground(0x000000)
    gpu.setBackground(0xFFCC66)
    gpu.set(math.floor((W - #title) / 2) + 1, 2, title)

    gpu.setForeground(0xCCE8FF)
    gpu.setBackground(0x0A0E1A)

    local lines = {
      "GUI modules are not loaded.",
      "Third-party scripts are disabled.",
      "Only built-in shell commands are available.",
      "",
      "To exit safe mode, set shell=Default in settings or run:",
      "  echo 'shell=Default' >> /home/.atomos_config  &&  reboot",
      "",
      "Press ENTER for shell..."
    }

    for i, line in ipairs(lines) do
      gpu.set(4, 5 + i, line)
    end
  else
    print("AtomOS Safe Mode")
    print("GUI modules disabled. Press ENTER for shell.")
  end

  -- Wait for key
  local event = require("event")
  while true do
    local _, _, _, code = event.pull("key_down")
    if code == require("keyboard").keys.enter then break end
    if code == require("keyboard").keys.q then
      -- Reboot out of safe mode
      local f = io.open(CONFIG_PATH, "w")
      if f then
        f:write("sound=" .. (readConfig("sound", "Enabled")) .. "\n")
        f:write("shell=Default\n")
        f:write("boot=" .. boot .. "\n")
        f:close()
      end
      computer.shutdown(true)
    end
  end

  term.clear()
  require("shell").execute("/bin/shell")
  return
end

-- ==============================================================
-- Diagnostics Mode
-- ==============================================================
if boot == "Diagnostics" then
  local ok, diag = pcall(require, "diagnostics")
  if ok and diag.run then
    local result = diag.run()
    if result == "shell" then
      term.clear()
      require("shell").execute("/bin/shell")
    end
  else
    print("AtomOS: diagnostics module not found, falling back to shell")
    os.sleep(2)
    require("shell").execute("/bin/shell")
  end
  return
end

-- ==============================================================
-- Terminal Mode
-- ==============================================================
if boot == "Terminal" then
  require("shell").execute("/bin/shell")
  return
end

-- ==============================================================
-- Home GUI (default)
-- ==============================================================
local ok, err = pcall(dofile, "/home/home.lua")
if not ok then
  computer.beep(400, 0.3)
  term.clear()
  print("AtomOS Error: " .. tostring(err))
  print("Press any key for shell...")
  require("event").pull("key_down")
  require("shell").execute("/bin/shell")
end

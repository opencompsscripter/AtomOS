-- install.lua - AtomOS Installer
local component = require("component")
local fs = require("filesystem")
local term = require("term")
local internet = require("internet")
local gpu = component.gpu
local W, H = gpu.getResolution()

local OWNER = "opencompsscripter"
local REPO = "atomOS"
local BASE = "https://raw.githubusercontent.com/" .. OWNER .. "/" .. REPO .. "/main/"
local files = {
 { s="apps.lua", d="apps.lua" },
 { s="fileman.lua", d="fileman.lua" },
 { s="home.lua", d="home.lua" },
 { s="network.lua", d="network.lua" },
 { s="settings.lua", d="settings.lua" },
 { s="sysinfo.lua", d="sysinfo.lua" },
 { s="diagnostics.lua", d="diagnostics.lua" },
 { s="assistant.lua", d="assistant.lua" },
}
local C = { bg=0x0A0E1A, panel=0x0F1628, accent=0x00D4FF, dim=0x1E3A5F,
 muted=0x4A6A8A, bright=0xCCE8FF, green=0x00FF88, red=0xFF4444 }

local function put(x, y, t, fg, bg)
 gpu.setForeground(fg or C.accent); gpu.setBackground(bg or C.bg); gpu.set(x, y, t)
end
local function row(y, fg, bg, ch)
 gpu.setForeground(fg or C.dim); gpu.setBackground(bg or C.bg); gpu.fill(1, y, W, 1, ch or " ")
end
local function center(t, y, fg, bg)
 put(math.max(1, math.floor((W-#t)/2)+1), y, t, fg, bg)
end
local function cls() gpu.setBackground(C.bg); gpu.setForeground(C.accent); term.clear() end

local function chrome()
 cls()
 row(1, C.bg, C.accent); put(math.floor((W-20)/2)+1, 1, " AtomOS Installer ", C.bg, C.accent)
 center("github.com/" .. OWNER .. "/" .. REPO, 3, C.muted, C.bg)
 row(5, C.dim, C.bg, "-"); row(H-7, C.dim, C.bg, "-")
end

local function progress(cur, tot, msg)
 local BAR = math.min(50, W-16)
 local filled = math.floor(BAR * cur / tot)
 for r = H-6, H-1 do row(r, C.panel, C.panel) end
 local step = string.format("(%d/%d)", cur, tot)
 local lx = math.max(1, math.floor((W - #step - 2 - #msg)/2)+1)
 put(lx, H-5, step, C.muted, C.panel)
 put(lx+#step+2, H-5, msg, C.bright, C.panel)
 local bx = math.max(1, math.floor((W-BAR)/2)+1)
 row(H-3, C.dim, C.panel)
 gpu.setForeground(C.dim); gpu.setBackground(C.panel)
 gpu.set(bx-1, H-3, "["); gpu.set(bx+BAR, H-3, "]")
 if filled > 0 then
 gpu.setForeground(0x0D6E8A); gpu.setBackground(C.panel); gpu.fill(bx, H-3, filled, 1, "=")
 gpu.setForeground(C.accent); gpu.fill(bx, H-3, math.max(1, filled-1), 1, "=")
 end
 put(bx+BAR+2, H-3, string.format("%3d%%", math.floor(cur/tot*100)), C.accent, C.panel)
end

local function download(name)
 local ok, h = pcall(function() return internet.request(BASE .. name) end)
 if not ok then return nil, "network error" end
 local buf = ""
 for chunk in h do buf = buf .. chunk end
 if #buf < 10 then return nil, "empty response" end
 return buf
end

local function writeAutorun()
 local src = download("autorun.lua") or [[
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
  local f, err = io.open(CONFIG_PATH, "r")
  if not f then return default end
  for line in f:lines() do
    local k, v = line:match("^(%w+)%s*=%s*(.+)$")
    if k == key then f:close(); return v end
  end
  f:close()
  return default
end

local boot = readConfig("boot", "Home GUI")

if boot == "Diagnostics" then
  local ok, diag = pcall(require, "diagnostics")
  if ok and diag.run then
    local result = diag.run()
    if result == "shell" then
      term.clear()
      require("shell").execute("/bin/shell")
    end
  else
    print("AtomOS: diagnostics not found, falling back to shell")
    os.sleep(2)
    require("shell").execute("/bin/shell")
  end
  return
end

if boot == "Terminal" then
  require("shell").execute("/bin/shell")
  return
end

term.clear()
local ok, err = pcall(dofile, "/home/home.lua")
if not ok then
  computer.beep(400, 0.3)
  print("AtomOS Error: " .. tostring(err))
  print("Press any key for shell...")
  require("event").pull("key_down")
  require("shell").execute("/bin/shell")
end]]
 local f = io.open("/autorun.lua", "w"); if not f then return false end
 f:write(src); f:close(); return true
end

-- ── Main ──────────────────────────────────────────────────────────────────────
if not internet then
 cls(); center("Internet card not found!", math.floor(H/2), C.red, C.bg); os.sleep(4); return
end

chrome(); center("Connecting to GitHub...", math.floor(H/2), C.muted, C.bg)
local first, err = download("apps.lua")
if not first then
 result(false, "Cannot reach repo: " .. (err or "?")); center("Press any key.", H-2, C.muted, C.bg)
 require("event").pull("key_down"); term.clear(); return
end

if not fs.exists("/home") then fs.makeDirectory("/home") end
chrome(); center("Downloading...", math.floor(H/2)-1, C.muted, C.bg)

local ok, reason = true, nil
local total = #files + 1
for i, f in ipairs(files) do
 progress(i-1, total, "downloading " .. f.s)
 local data = (i == 1) and first or download(f.s)
 if not data then reason = "Failed: " .. f.s; ok = false; break end
 local fh = io.open("/home/" .. f.d, "w")
 if not fh then reason = "Cannot write " .. f.d; ok = false; break end
 fh:write(data); fh:close()
 progress(i, total, f.d .. " written"); os.sleep(0.04)
end

if ok then
 progress(#files, total, "writing autorun.lua")
 if not writeAutorun() then reason = "Cannot write /autorun.lua"; ok = false
 else progress(total, total, "done"); os.sleep(0.3) end
end

if ok then
 cls()
 local m = math.floor(H/2)
 row(1, C.bg, C.green); put(math.floor((W-32)/2)+1, 1, " AtomOS installed successfully ", C.bg, C.green)
 center("Press any key to reboot.", m, C.accent, C.bg)
 require("event").pull("key_down")
 require("computer").shutdown(true)
else
 cls()
 if reason then
 local m = math.floor(H/2)
 row(1, C.bg, C.red); put(math.floor((W-22)/2)+1, 1, " Installation failed ", C.bg, C.red)
 local r = #reason > W-4 and reason:sub(1,W-7).."..." or reason
 center(r, m, 0xFF8888, C.bg)
 row(m+2, C.dim, C.bg, "-")
 center("Check connection and repo URL, then run the installer again.", m+4, C.muted, C.bg)
 end
 center("Press any key to exit.", H-2, C.muted, C.bg)
 require("event").pull("key_down")
 term.clear()
end

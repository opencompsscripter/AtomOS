-- diagnostics.lua - AtomOS Diagnostic Mode
-- Runs hardware checks, filesystem checks, and network tests.
-- Can be launched from autorun or called standalone.

local component = require("component")
local computer  = require("computer")
local event     = require("event")
local term      = require("term")
local fs        = require("filesystem")

local gpu = component.gpu

-- ── Colors ────────────────────────────────────────────────────
local BG      = 0x0A0E1A
local PANEL   = 0x0F1628
local BORDER  = 0x1E3A5F
local ACCENT  = 0x00D4FF
local ADIM    = 0x007A99
local GREEN   = 0x00FF88
local RED     = 0xFF4444
local WARN    = 0xFFCC66
local TEXT    = 0xCCE8FF
local TDIM    = 0x4A6A8A
local TITLE   = 0x00FFCC

local M = {}

-- ── Helpers ───────────────────────────────────────────────────
local function center(text, y, fg, bg)
  gpu.setForeground(fg or TEXT)
  gpu.setBackground(bg or BG)
  gpu.set(math.floor((gpu.getResolution() - #tostring(text)) / 2) + 1, y, tostring(text))
end

local function formatBytes(bytes)
  if bytes >= 1024*1024 then
    return string.format("%.2f MB", bytes / (1024*1024))
  elseif bytes >= 1024 then
    return string.format("%.2f KB", bytes / 1024)
  else
    return string.format("%d B", bytes)
  end
end

local testsPassed = 0
local testsFailed = 0
local testsWarned = 0

local function pass(label, detail)
  testsPassed = testsPassed + 1
  return { label = label, detail = tostring(detail), status = "PASS", color = GREEN }
end

local function fail(label, detail)
  testsFailed = testsFailed + 1
  return { label = label, detail = tostring(detail), status = "FAIL", color = RED }
end

local function warn(label, detail)
  testsWarned = testsWarned + 1
  return { label = label, detail = tostring(detail), status = "WARN", color = WARN }
end

-- ── Tests ─────────────────────────────────────────────────────

local function testGPU()
  if component.isAvailable("gpu") then
    local W, H = gpu.getResolution()
    local screen = gpu.getScreen()
    if screen then
      return pass("GPU + Screen", W .. "x" .. H)
    end
    return warn("GPU", "No screen bound (resolution: " .. W .. "x" .. H .. ")")
  end
  return fail("GPU", "No GPU available")
end

local function testRAM()
  local free = computer.freeMemory()
  local total = computer.totalMemory()
  if total > 0 then
    local pct = math.floor((total - free) / total * 100)
    if pct > 90 then
      return warn("Memory", formatBytes(free) .. " free / " .. formatBytes(total) .. " (" .. pct .. "% used)")
    end
    return pass("Memory", formatBytes(free) .. " free / " .. formatBytes(total) .. " (" .. pct .. "% used)")
  end
  return fail("Memory", "Unable to read memory info")
end

local function testFilesystem()
  local homeOk = fs.exists("/home")
  local tmpOk = fs.exists("/tmp")
  if homeOk and tmpOk then
    return pass("Filesystem", "/home OK, /tmp OK")
  elseif homeOk then
    return warn("Filesystem", "/home OK, /tmp missing")
  else
    return fail("Filesystem", "Critical: /home not found")
  end
end

local function testNetwork()
  for _, ctype in component.list() do
    if ctype == "modem" then
      return pass("Network", "Modem detected")
    end
  end
  return warn("Network", "No modem found")
end

local function testInternet()
  local internet = require("internet")
  if internet then
    local ok, result = pcall(internet.request, "https://google.com")
    if ok then
      return pass("Internet", "Reachable")
    end
    return warn("Internet", "Cannot reach external host")
  end
  return warn("Internet", "No internet card")
end

local function testEnergy()
  local energy = computer.energy() or 0
  local maxEnergy = computer.maxEnergy() or 0
  if maxEnergy > 0 then
    local pct = math.floor(energy / maxEnergy * 100)
    if pct < 10 then
      return warn("Energy", string.format("%.0f / %.0f (%d%%)", energy, maxEnergy, pct))
    end
    return pass("Energy", string.format("%.0f / %.0f (%d%%)", energy, maxEnergy, pct))
  end
  return warn("Energy", "No energy system (creative mode?)")
end

local function testUptime()
  local up = computer.uptime()
  local hours = math.floor(up / 3600)
  local mins = math.floor((up % 3600) / 60)
  local secs = math.floor(up % 60)
  local str
  if hours > 0 then
    str = string.format("%dh %dm %ds", hours, mins, secs)
  else
    str = string.format("%dm %ds", mins, secs)
  end
  return pass("Uptime", str)
end

local function testBootFiles()
  local files = { "home.lua", "apps.lua", "fileman.lua", "settings.lua", "network.lua", "autorun.lua" }
  local missing = {}
  for _, f in ipairs(files) do
    if not fs.exists("/home/" .. f) then
      table.insert(missing, f)
    end
  end
  if #missing == 0 then
    return pass("Boot files", "All " .. #files .. " modules present")
  end
  return warn("Boot files", "Missing: " .. table.concat(missing, ", "))
end

-- ── Main ──────────────────────────────────────────────────────
function M.run()
  local W, H = gpu.getResolution()
  term.setCursorBlink(false)
  gpu.setBackground(BG)
  gpu.fill(1, 1, W, H, " ")

  -- Title
  gpu.setBackground(PANEL)
  gpu.fill(1, 1, W, 3, " ")
  center("-- AtomOS Diagnostics --", 2, TITLE, PANEL)

  local function drawLine(y, left, right, color)
    gpu.setForeground(color or TEXT)
    gpu.setBackground(BG)
    local w = W - 4
    local pad = w - #left - #right
    if pad < 1 then pad = 1 end
    gpu.set(2, y, left .. string.rep(".", pad) .. right)
  end

  local allTests = {
    testCPU, testGPU, testRAM, testEnergy,
    testFilesystem, testBootFiles,
    testUptime, testNetwork
  }

  -- Run tests
  testsPassed = 0
  testsFailed = 0
  testsWarned = 0

  local results = {}
  local y = 5
  for i, testFn in ipairs(allTests) do
    -- Show spinner-ish status
    local label = "Running test " .. i .. "/" .. #allTests .. "..."
    center(label, y, ADIM)
    os.sleep(0.15)

    local result = testFn()
    table.insert(results, result)

    drawLine(y, "  " .. result.label, "[" .. result.status .. "]  " .. result.detail, result.color)
    y = y + 1
  end

  y = y + 1

  -- Summary
  gpu.setBackground(PANEL)
  gpu.fill(2, y, W - 4, 2, " ")
  local total = testsPassed + testsFailed + testsWarned
  local summary
  if testsFailed == 0 and testsWarned == 0 then
    summary = "ALL " .. total .. " TESTS PASSED"
    gpu.setForeground(GREEN)
  elseif testsFailed > 0 then
    summary = testsPassed .. " passed, " .. testsFailed .. " failed, " .. testsWarned .. " warnings"
    gpu.setForeground(RED)
  else
    summary = testsPassed .. " passed, " .. testsWarned .. " warnings"
    gpu.setForeground(WARN)
  end
  gpu.setBackground(PANEL)
  gpu.set(4, y, summary)
  y = y + 2

  -- Footer
  gpu.setForeground(ADIM)
  gpu.setBackground(BG)
  center("[ENTER] Re-run   [Q] Exit to shell   [R] Reboot", H - 1)

  -- Wait for key
  while true do
    local _, _, _, code = event.pull("key_down")
    if code == require("keyboard").keys.q then
      term.clear()
      return "shell"
    elseif code == require("keyboard").keys.r then
      computer.shutdown(true)
    elseif code == require("keyboard").keys.enter then
      -- Re-run
      gpu.setBackground(BG)
      gpu.fill(1, 1, W, H, " ")
      center("-- AtomOS Diagnostics --", 2, TITLE, PANEL)
      y = 5
      testsPassed = 0
      testsFailed = 0
      testsWarned = 0
      results = {}
      for i, testFn in ipairs(allTests) do
        result = testFn()
        table.insert(results, result)
        drawLine(y, "  " .. result.label, "[" .. result.status .. "]  " .. result.detail, result.color)
        y = y + 1
      end
      y = y + 1
      gpu.setBackground(PANEL)
      gpu.fill(2, y, W - 4, 2, " ")
      total = testsPassed + testsFailed + testsWarned
      if testsFailed == 0 and testsWarned == 0 then
        summary = "ALL " .. total .. " TESTS PASSED"
        gpu.setForeground(GREEN)
      elseif testsFailed > 0 then
        summary = testsPassed .. " passed, " .. testsFailed .. " failed, " .. testsWarned .. " warnings"
        gpu.setForeground(RED)
      else
        summary = testsPassed .. " passed, " .. testsWarned .. " warnings"
        gpu.setForeground(WARN)
      end
      gpu.setBackground(PANEL)
      gpu.set(4, y, summary)
      gpu.setForeground(ADIM)
      gpu.setBackground(BG)
      center("[ENTER] Re-run   [Q] Exit to shell   [R] Reboot", H - 1)
    end
  end
end

return M

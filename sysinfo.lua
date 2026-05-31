local component = require("component")
local computer  = require("computer")
local event     = require("event")
local term      = require("term")

local gpu = component.gpu
local W, H = gpu.getResolution()

local BG     = 0x0A0E1A
local PANEL  = 0x0F1628
local ACCENT = 0x00FFCC
local ADIM   = 0x007A99
local STATUS = 0x00FF88
local TEXT   = 0xCCE8FF
local TDIM   = 0x4A6A8A

local M = {}

local function center(text, y, fg, bg)
    gpu.setForeground(fg or TEXT)
    gpu.setBackground(bg or BG)
    -- Ensure we don't try to sub/length a nil value
    text = tostring(text)
    gpu.set(math.floor((W - #text) / 2) + 1, y, text)
end

local function drawFooter()
    gpu.setForeground(ADIM)
    gpu.setBackground(PANEL)
    center("Press any key to return...", H - 1) -- Shifted down slightly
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

function M.run()
    term.setCursorBlink(false)
    gpu.setBackground(BG)
    gpu.fill(1, 1, W, H, " ")

    -- Title Bar
    gpu.setBackground(PANEL)
    gpu.fill(1, 1, W, 3, " ")
    center("-- System Information --", 2, ACCENT, PANEL)

    local row = 5
    local function infoLine(label, value)
        center(label .. tostring(value), row)
        row = row + 1
    end

    -- Core computer info
    infoLine("Address        : ", computer.address())
    local tmpAddr = computer.tmpAddress()
    infoLine("Temp FS Addr   : ", tmpAddr and (tmpAddr:sub(1,8) .. "...") or "none")
    infoLine("Runlevel       : ", computer.runlevel())
    infoLine("Uptime         : ", string.format("%.0f s", computer.uptime()))
    infoLine("Free Memory    : ", formatBytes(computer.freeMemory()))
    infoLine("Total Memory   : ", formatBytes(computer.totalMemory()))

    local bootAddr = computer.getBootAddress()
    infoLine("Boot Address   : ", bootAddr and (bootAddr:sub(1,8) .. "...") or "none")

    -- Energy
    local energy = computer.energy() or 0
    local maxEnergy = computer.maxEnergy() or 0
    infoLine("Energy         : ", string.format("%.0f / %.0f", energy, maxEnergy))

    row = row + 1

    -- CPU info
    local cpuAddr, cpuType = next(component.list("cpu"))
    if cpuAddr then
        infoLine("CPU Type       : ", cpuType)
        infoLine("CPU Address    : ", cpuAddr:sub(1,8) .. "...")
    else
        infoLine("CPU            : ", "Not detected")
    end

    -- GPU + Screen info
    if component.isAvailable("gpu") then
        local screenAddr = gpu.getScreen()
        -- FIX: Use .address property
        infoLine("GPU Address    : ", gpu.address:sub(1,8) .. "...")
        infoLine("Screen Address : ", screenAddr and (screenAddr:sub(1,8) .. "...") or "none")
        infoLine("Screen Size    : ", W .. " x " .. H)
    end

    row = row + 1
    center("Components:", row, STATUS)
    row = row + 1

    gpu.setForeground(TDIM)
    local compRow = row
    for addr, ctype in component.list() do
        if compRow >= H - 3 then
            center("... more components ...", compRow, TDIM)
            break
        end
        center("- " .. ctype .. " (" .. addr:sub(1, 8) .. "...)", compRow)
        compRow = compRow + 1
    end

    drawFooter()
    event.pull("key_down")
    gpu.setBackground(0x000000)
    gpu.setForeground(0xFFFFFF)
    term.clear()
end

-- Add this so you can run it via 'my_script.lua' directly
if debug.getinfo(2) == nil then
    M.run()
end

return M

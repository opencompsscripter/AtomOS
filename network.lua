local component = require("component")
local event     = require("event")
local keyboard  = require("keyboard")
local term      = require("term")
local os        = require("os")

local gpu = component.gpu
local W, H = gpu.getResolution()

local BG     = 0x0A0E1A
local PANEL  = 0x0F1628
local ACCENT = 0x00D4FF
local ADIM   = 0x007A99
local STATUS = 0x00FF88
local TEXT   = 0xCCE8FF
local TDIM   = 0x4A6A8A

local M = {}

function M.run()
    term.setCursorBlink(false)
    gpu.setResolution(W, H)

    local function clear()
        gpu.setBackground(BG)
        gpu.fill(1, 1, W, H, " ")
    end

    local function center(text, y, fg, bg)
        gpu.setForeground(fg or TEXT)
        gpu.setBackground(bg or BG)
        gpu.set(math.floor((W - #text) / 2) + 1, y, text)
    end

    local function drawFooter()
        gpu.setForeground(ADIM)
        gpu.setBackground(PANEL)
        center("[B] Broadcast   [O] Open Channel   [C] Close Channel   [Q] Back", H - 2)
    end

    local function prompt(label)
        gpu.setBackground(PANEL)
        gpu.setForeground(TEXT)
        gpu.fill(1, H, W, 1, " ")
        gpu.set(math.floor((W - #label) / 2), H, label .. ": ")
        local input = ""
        while true do
            local _, _, char, code = event.pull("key_down")
            if code == keyboard.keys.enter then
                break
            elseif code == keyboard.keys.back then
                input = input:sub(1, -2)
            elseif char > 0 then
                input = input .. string.char(char)
            end
            gpu.fill(math.floor((W - #label) / 2) + #label + 2, H, W, 1, " ")
            gpu.set(math.floor((W - #label) / 2) + #label + 2, H, input)
        end
        return input
    end

    -- Detect modems
    local modems = {}
    for addr, ctype in component.list() do
        if ctype == "modem" then
            table.insert(modems, { proxy = component.proxy(addr), addr = addr })
        end
    end

    if #modems == 0 then
        clear()
        center("No network cards detected.", math.floor(H / 2), 0xFF4444)
        event.pull("key_down")
        return true
    end

    local modem     = modems[1].proxy
    local modemAddr = modems[1].addr

    local function drawInfo(statusMsg, statusColor)
        clear()
        -- title
        center("-- Network Manager --", 2, ACCENT, PANEL)

        local row = 4
        -- modem info
        center("Address: " .. modemAddr:sub(1,13) .. "...", row); row=row+1
        center("Wireless: " .. tostring(modem.isWireless and modem.isWireless()), row); row=row+1
        if modem.getStrength then
            center("Signal Strength: " .. tostring(modem.getStrength()), row); row=row+1
        end
        row = row + 1
        center("Opened Channels:", row, STATUS); row=row+1

        local openChannels = {}
        for ch = 1, 50 do
            if modem.isOpen and modem.isOpen(ch) then
                center("- Channel " .. ch, row, TEXT)
                table.insert(openChannels, ch)
                row = row + 1
            end
        end
        if #openChannels == 0 then
            center("None", row, TDIM)
            row = row + 1
        end

        if statusMsg then
            center(statusMsg, H - 5, statusColor or STATUS)
        end

        drawFooter()
        return openChannels
    end

    local openChannels = drawInfo()

    -- main loop
    while true do
        local _, _, _, code = event.pull("key_down")

        if code == keyboard.keys.q then
            return true
        elseif code == keyboard.keys.b then
            local msg = prompt("Message")
            if msg ~= "" then
                for _, ch in ipairs(openChannels) do
                    modem.broadcast(ch, msg)
                end
                drawInfo("Broadcast sent to all open channels", STATUS)
            else
                drawInfo("No message entered!", 0xFF4444)
            end
        elseif code == keyboard.keys.o then
            local ch = tonumber(prompt("Open channel"))
            if ch then
                modem.open(ch)
                drawInfo("Opened channel " .. ch, STATUS)
            else
                drawInfo("Invalid channel!", 0xFF4444)
            end
        elseif code == keyboard.keys.c then
            local ch = tonumber(prompt("Close channel"))
            if ch then
                modem.close(ch)
                drawInfo("Closed channel " .. ch, 0xFF8888)
            else
                drawInfo("Invalid channel!", 0xFF4444)
            end
        end
        openChannels = drawInfo()
    end
end

return M

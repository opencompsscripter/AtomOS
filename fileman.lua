-- fileman.lua (scrollable + delete + protected system files)

local component = require("component")
local fs        = require("filesystem")
local event     = require("event")
local term      = require("term")
local keyboard  = require("keyboard")

local gpu = component.gpu

local M = {}

-- ── Protected system files ───────────────────────────────────
local protectedFiles = {
  "apps.lua",
  "fileman.lua",
  "home.lua",
  "settings.lua"
}

-- ── Confirm dialog ───────────────────────────────────────────
local function confirm(msg)
  local W, H = gpu.getResolution()
  gpu.setBackground(0x111111)
  gpu.setForeground(0xFF4444)

  local x = math.floor((W - #msg) / 2)
  local y = math.floor(H / 2)

  gpu.fill(x - 2, y - 1, #msg + 4, 3, " ")
  gpu.set(x, y, msg)
  gpu.setForeground(0xFFFFFF)
  gpu.set(x, y + 1, "[Y] Yes   [N] No")

  while true do
    local _, _, _, code = event.pull("key_down")
    if code == keyboard.keys.y then return true end
    if code == keyboard.keys.n then return false end
  end
end

-- ── Delete file/folder ────────────────────────────────────────
local function deleteFile(p)
  local name = fs.name(p)

  -- Check if it's protected
  for _, f in ipairs(protectedFiles) do
    if name == f then
      local W, H = gpu.getResolution()
      gpu.setBackground(0x0A0E1A)
      gpu.fill(1, 1, W, H, " ")
      gpu.setForeground(0xFF4444)
      gpu.set(2, 2, "Cannot delete system file: " .. name)
      gpu.setForeground(0x4A6A8A)
      gpu.set(2, 4, "Press any key to continue...")
      event.pull("key_down")
      return
    end
  end

  -- Normal delete
  if not fs.exists(p) then return end
  if confirm("Delete '" .. name .. "' ?") then
    fs.remove(p)
  end
end

function M.run()
  local path = "/"
  local selected = 1
  local scroll = 0
  local files = {}

  local function list(dir)
    files = {}
    for f in fs.list(dir) do
      table.insert(files, f)
    end
    table.sort(files)
    selected = 1
    scroll = 0
  end

  local function isDir(p)
    return fs.isDirectory(p)
  end

  local function clampScroll()
    local _, H = gpu.getResolution()
    local maxVisible = H - 4
    if selected <= scroll then
      scroll = selected - 1
    elseif selected > scroll + maxVisible then
      scroll = selected - maxVisible
    end
    if scroll < 0 then scroll = 0 end
  end

  local function draw()
    local W, H = gpu.getResolution()
    local maxVisible = H - 4

    gpu.setBackground(0x0A0E1A)
    gpu.fill(1, 1, W, H, " ")

    gpu.setForeground(0x00D4FF)
    gpu.set(2, 1, "File Manager - " .. path)

    for i = 1, maxVisible do
      local index = i + scroll
      if index > #files then break end

      local file = files[index]
      local y = i + 2
      local full = fs.concat(path, file)

      if index == selected then
        gpu.setBackground(0x003355)
        gpu.setForeground(0xFFFFFF)
        gpu.fill(2, y, W - 2, 1, " ")
      else
        gpu.setBackground(0x0A0E1A)
        gpu.setForeground(0xCCE8FF)
      end

      local icon = isDir(full) and "[DIR] " or "[FILE]"
      gpu.set(3, y, icon .. file)
    end

    gpu.setForeground(0x4A6A8A)
    gpu.setBackground(0x0A0E1A)
    gpu.set(2, H, "[ENTER] Open Folder  [D] Delete  [BACK] Up  [Q] Exit")
  end

  -- Init
  list(path)

  while true do
    clampScroll()
    draw()

    local _, _, _, code = event.pull("key_down")

    if code == keyboard.keys.up then
      selected = selected - 1
      if selected < 1 then selected = #files end

    elseif code == keyboard.keys.down then
      selected = selected + 1
      if selected > #files then selected = 1 end

    elseif code == keyboard.keys.enter then
      local name = files[selected]
      local full = fs.concat(path, name)
      if isDir(full) then
        path = full
        list(path)
      end

    elseif code == keyboard.keys.d then
      local name = files[selected]
      local full = fs.concat(path, name)
      deleteFile(full)
      list(path)

    elseif code == keyboard.keys.back then
      if path ~= "/" then
        path = fs.path(path) or "/"
        list(path)
      end

    elseif code == keyboard.keys.q then
      term.clear()
      return true
    end
  end
end

return M

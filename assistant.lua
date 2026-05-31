-- assistant.lua - AtomOS AI Assistant
-- A scrollable terminal chatbox connected to the DeepSeek API.
--
-- Setup: Create /home/.assistant_key with your DeepSeek API key.
--   echo "sk-your-key-here" > /home/.assistant_key
--
-- Controls:
--   Type and press ENTER to send
--   UP/DOWN to scroll through chat history
--   Q or ESC to exit

local component = require("component")
local event     = require("event")
local term      = require("term")
local keyboard  = require("keyboard")
local internet  = require("internet")
local filesystem = require("filesystem")
local os        = require("os")

-- ── Colors ────────────────────────────────────────────────────
local BG       = 0x0A0E1A
local HEADER   = 0x0F1628
local USER_BG  = 0x0F1628
local AI_BG    = 0x111E33
local INPUT_BG = 0x112233
local BORDER   = 0x1E3A5F
local ACCENT   = 0x00D4FF
local TITLE    = 0x00FFCC
local TDIM     = 0x4A6A8A
local TEXT     = 0xCCE8FF
local USER_CLR = 0x00FF88
local AI_CLR   = 0x00D4FF
local STATUS   = 0xFFCC66
local ERROR_CLR = 0xFF4444

local M = {}

-- ══════════════════════════════════════════════════════════════
-- Pure-Lua JSON (encode + decode, no external libs)
-- ══════════════════════════════════════════════════════════════
local json = {}

-- Helper: peek single char at position
local function charAt(s, p)
  if p < 1 or p > #s then return "" end
  return string.sub(s, p, p)
end

-- Helper: compare range
local function rangeEq(s, p, expected)
  return string.sub(s, p, p + #expected - 1) == expected
end

function json.encode(val, depth)
  depth = depth or 0
  if depth > 20 then return '""' end

  local t = type(val)
  if t == "nil" then
    return "null"
  elseif t == "boolean" then
    return val and "true" or "false"
  elseif t == "number" then
    if val ~= val then return "null" end
    return tostring(val)
  elseif t == "string" then
    return '"' .. val:gsub('[%c"\\]', {
      ['"']  = '\\"',
      ['\\'] = '\\\\',
      ['\n'] = '\\n',
      ['\r'] = '\\r',
      ['\t'] = '\\t',
      ['\b'] = '\\b',
      ['\f'] = '\\f',
    }) .. '"'
  elseif t ~= "table" then
    return '"' .. tostring(val) .. '"'
  end

  local isArray, maxN = true, 0
  for k in pairs(val) do
    if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
      isArray = false
      break
    end
    if k > maxN then maxN = k end
  end

  if isArray then
    local parts = {}
    for i = 1, maxN do
      parts[i] = json.encode(val[i], depth + 1)
    end
    return "[" .. table.concat(parts, ",") .. "]"
  else
    local keys, parts = {}, {}
    for k in pairs(val) do keys[#keys + 1] = k end
    table.sort(keys)
    for i, k in ipairs(keys) do
      parts[i] = json.encode(k, depth + 1) .. ":" .. json.encode(val[k], depth + 1)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
end

function json.decode(s)
  if not s or #s == 0 then return nil end
  local pos = 1

  -- Pre-declare all function names so LuaJIT resolves them as upvalues,
  -- not globals (forward references in local function are globals in Lua 5.1)
  local skipWS, parseString, parseNumber, parseObject, parseArray, parseValue

  skipWS = function()
    while pos <= #s do
      local c = charAt(s, pos)
      if c == " " or c == "\n" or c == "\r" or c == "\t" then
        pos = pos + 1
      else
        break
      end
    end
  end

  parseString = function()
    if charAt(s, pos) ~= '"' then return nil end
    pos = pos + 1
    local buf = {}
    while pos <= #s do
      local ch = charAt(s, pos)
      if ch == '"' then
        pos = pos + 1
        return table.concat(buf)
      elseif ch == "\\" then
        pos = pos + 1
        if pos > #s then break end
        local esc = charAt(s, pos)
        if esc == '"' then buf[#buf + 1] = '"'
        elseif esc == "\\" then buf[#buf + 1] = "\\"
        elseif esc == "/" then buf[#buf + 1] = "/"
        elseif esc == "b" then buf[#buf + 1] = "\b"
        elseif esc == "f" then buf[#buf + 1] = "\f"
        elseif esc == "n" then buf[#buf + 1] = "\n"
        elseif esc == "r" then buf[#buf + 1] = "\r"
        elseif esc == "t" then buf[#buf + 1] = "\t"
        elseif esc == "u" then
          if pos + 4 <= #s then
            local hex = string.sub(s, pos + 1, pos + 4)
            local cp = tonumber(hex, 16)
            if cp and cp < 128 then
              buf[#buf + 1] = string.char(cp)
              pos = pos + 4
            elseif cp then
              buf[#buf + 1] = "?"
              pos = pos + 4
            end
          end
        else
          buf[#buf + 1] = esc
        end
        pos = pos + 1
      else
        buf[#buf + 1] = ch
        pos = pos + 1
      end
    end
    return table.concat(buf)
  end

  parseNumber = function()
    local start = pos
    if charAt(s, pos) == "-" then pos = pos + 1 end
    while pos <= #s do
      local c = charAt(s, pos)
      if (c >= "0" and c <= "9") or c == "." or c == "e" or c == "E" or c == "+" or c == "-" then
        pos = pos + 1
      else
        break
      end
    end
    local numStr = string.sub(s, start, pos - 1)
    return tonumber(numStr) or 0
  end

  parseObject = function()
    if charAt(s, pos) ~= "{" then return nil end
    pos = pos + 1
    local obj = {}
    skipWS()
    if charAt(s, pos) == "}" then pos = pos + 1; return obj end
    while true do
      skipWS()
      local key = parseValue()
      if key == nil then break end
      skipWS()
      if charAt(s, pos) == ":" then pos = pos + 1 end
      skipWS()
      local val = parseValue()
      obj[tostring(key)] = val
      skipWS()
      if charAt(s, pos) == "}" then pos = pos + 1; break end
      if charAt(s, pos) == "," then pos = pos + 1 end
    end
    return obj
  end

  parseArray = function()
    if charAt(s, pos) ~= "[" then return nil end
    pos = pos + 1
    local arr = {}
    skipWS()
    if charAt(s, pos) == "]" then pos = pos + 1; return arr end
    local idx = 1
    while true do
      skipWS()
      arr[idx] = parseValue()
      idx = idx + 1
      skipWS()
      if charAt(s, pos) == "]" then pos = pos + 1; break end
      if charAt(s, pos) == "," then pos = pos + 1 end
    end
    return arr
  end

  parseValue = function()
    skipWS()
    if pos > #s then return nil end
    local c = charAt(s, pos)

    if c == "n" and rangeEq(s, pos, "null") then
      pos = pos + 4
      return nil
    elseif c == "t" and rangeEq(s, pos, "true") then
      pos = pos + 4
      return true
    elseif c == "f" and rangeEq(s, pos, "false") then
      pos = pos + 5
      return false
    elseif c == '"' then
      return parseString()
    elseif c == "{" then
      return parseObject()
    elseif c == "[" then
      return parseArray()
    elseif c == "-" or (c >= "0" and c <= "9") then
      return parseNumber()
    end
    return nil
  end

  return parseValue()
end

-- ══════════════════════════════════════════════════════════════
-- API Config
-- ══════════════════════════════════════════════════════════════
local API_URL = "https://api.deepseek.com/v1/chat/completions"
local API_KEY = ""
local KEY_PATH = "/home/.assistant_key"

local function loadKey()
  if filesystem.exists(KEY_PATH) then
    local f = io.open(KEY_PATH, "r")
    if f then
      API_KEY = f:read("*a"):gsub("%s+", "")
      f:close()
    end
  end
end

local function saveKey(key)
  local f = io.open(KEY_PATH, "w")
  if f then
    f:write(key)
    f:close()
    API_KEY = key
  end
end

-- ══════════════════════════════════════════════════════════════
-- Screen
-- ══════════════════════════════════════════════════════════════
local gpu = component.gpu
local W, H = gpu.getResolution()
W = math.max(W, 80)
H = math.max(H, 25)

local CHAT_Y    = 3
local CHAT_H    = H - 5
local INPUT_Y   = H

-- ══════════════════════════════════════════════════════════════
-- State
-- ══════════════════════════════════════════════════════════════
local messages = {}
local history  = {}
local scroll   = 0
local inputBuf = ""

-- ══════════════════════════════════════════════════════════════
-- Text wrapping
-- ══════════════════════════════════════════════════════════════
local function wrapText(text, maxW)
  if not text then return { "" } end
  local lines = {}
  for word in text:gmatch("%S+") do
    if #lines == 0 then
      lines[1] = word
    elseif #lines[#lines] + 1 + #word <= maxW then
      lines[#lines] = lines[#lines] .. " " .. word
    else
      lines[#lines + 1] = word
    end
  end
  if #lines == 0 then lines = { "" } end
  return lines
end

-- ══════════════════════════════════════════════════════════════
-- Drawing
-- ══════════════════════════════════════════════════════════════
local function drawHeader()
  gpu.setBackground(HEADER)
  gpu.fill(1, 1, W, 2, " ")
  gpu.setForeground(TITLE)
  local t = "  AtomOS Assistant  "
  gpu.set(math.floor((W - #t) / 2) + 1, 1, t)

  gpu.setForeground(TDIM)
  gpu.setBackground(HEADER)
  local info = "Type & Enter to send  |  Q=Exit"
  gpu.set(math.floor((W - #info) / 2) + 1, 2, info)
end

local function drawSeparator()
  gpu.setForeground(BORDER)
  gpu.setBackground(BG)
  gpu.fill(1, H - 1, W, 1, "=")
end

local function drawInput()
  gpu.setBackground(INPUT_BG)
  gpu.fill(1, INPUT_Y, W, 1, " ")

  gpu.setForeground(ACCENT)
  gpu.set(2, INPUT_Y, ">")

  gpu.setForeground(TEXT)
  local display = inputBuf
  local maxW = W - 4
  if #display > maxW then
    display = string.sub(display, #display - maxW + 1)
  end
  gpu.set(4, INPUT_Y, display)
end

local function drawChat()
  local gH = CHAT_H

  local flat = {}
  local totalLines = 0
  for _, msg in ipairs(history) do
    local label, color
    if msg.role == "user" then
      label = "[You]"
      color = USER_CLR
    else
      label = "[AI]"
      color = AI_CLR
    end
    local wrapped = wrapText(msg.content, W - 4)
    table.insert(flat, { label = label, lines = wrapped, color = color })
    totalLines = totalLines + #wrapped + 1
  end

  if totalLines <= gH then
    scroll = 0
  elseif scroll > totalLines - gH then
    scroll = totalLines - gH
  end
  if scroll < 0 then scroll = 0 end

  gpu.setBackground(BG)
  gpu.fill(1, CHAT_Y, W, gH, " ")

  local lineIdx = 0
  local drawY = CHAT_Y

  for _, block in ipairs(flat) do
    local blockSize = 1 + #block.lines
    if lineIdx + blockSize > scroll then
      local localStart = math.max(1, scroll - lineIdx + 1)
      for i = localStart, 1 + #block.lines do
        if drawY <= CHAT_Y + gH - 1 then
          if i == 1 then
            gpu.setForeground(block.color)
            gpu.setBackground(BG)
            gpu.set(2, drawY, block.label)
          else
            gpu.setForeground(TEXT)
            gpu.setBackground(BG)
            gpu.set(3, drawY, block.lines[i - 1])
          end
          drawY = drawY + 1
        end
      end
    end
    lineIdx = lineIdx + blockSize
  end

  if totalLines > gH then
    local pct = math.floor((scroll / math.max(1, totalLines - gH)) * 100)
    gpu.setForeground(TDIM)
    gpu.setBackground(BG)
    gpu.set(W - 5, H - 1, string.format("%3d%%", pct))
  end
end

local function drawStatus(msg, color)
  gpu.setForeground(color or STATUS)
  gpu.setBackground(HEADER)
  gpu.fill(1, 1, W, 1, " ")
  gpu.set(2, 1, msg)
end

local function redraw()
  gpu.setBackground(BG)
  gpu.fill(1, 1, W, H, " ")
  drawHeader()
  drawChat()
  drawSeparator()
  drawInput()
end

-- ══════════════════════════════════════════════════════════════
-- DeepSeek API Call
-- ══════════════════════════════════════════════════════════════
local function callDeepSeek()
  if API_KEY == "" then
    return nil, "No API key configured. Create " .. KEY_PATH
  end

  local payload = json.encode({
    model      = "deepseek-chat",
    messages   = messages,
    stream     = false,
    max_tokens = 2048,
  })

  -- OC internet.request(url, data, headers, method) returns an ITERATOR.
  -- Usage: for chunk in handle do result = result .. chunk end

  local ok, result = pcall(function()
    local headers = {
      ["Content-Type"]  = "application/json",
      ["Authorization"] = "Bearer " .. API_KEY,
    }

    local iterator = internet.request(API_URL, payload, headers, "POST")
    local body = ""
    for chunk in iterator do
      body = body .. chunk
    end

    local data = json.decode(body)
    if data and data.choices and data.choices[1] then
      return data.choices[1].message.content
    elseif data and data.error then
      error(data.error.message or tostring(data.error))
    else
      error("Response: " .. string.sub(body, 1, 300))
    end
  end)

  if ok then
    return result, nil
  else
    return nil, tostring(result)
  end
end

-- ══════════════════════════════════════════════════════════════
-- Input Handler
-- ══════════════════════════════════════════════════════════════
local BACKSPACE_VAL = 14  -- keyboard.keys.backspace = 0x0E

local function readInput()
  while true do
    local _, _, char, code = event.pull("key_down")

    if code == keyboard.keys.enter then
      local msg = inputBuf
      inputBuf = ""
      drawInput()
      return msg

    elseif code == BACKSPACE_VAL then
      inputBuf = string.sub(inputBuf, 1, -2)
      drawInput()

    elseif code == keyboard.keys.up then
      scroll = math.max(0, scroll - 1)
      drawChat()

    elseif code == keyboard.keys.down then
      scroll = scroll + 1
      drawChat()

    elseif code == keyboard.keys.q or code == keyboard.keys.escape then
      return nil

    elseif char >= 32 and char < 127 then
      inputBuf = inputBuf .. string.char(char)
      drawInput()
    end
  end
end

-- ══════════════════════════════════════════════════════════════
-- Key Setup Screen
-- ══════════════════════════════════════════════════════════════
local function keySetup()
  gpu.setBackground(BG)
  gpu.fill(1, 1, W, H, " ")

  gpu.setForeground(TITLE)
  local t = "API Key Setup"
  gpu.set(math.floor((W - #t) / 2) + 1, 3, t)

  local cmds = {
    "Paste your DeepSeek API key below.",
    "",
    "Saved to: " .. KEY_PATH,
    "",
    "Get one at: platform.deepseek.com/api_keys",
    "",
    "Press ENTER to save | Q to skip"
  }

  gpu.setForeground(TDIM)
  gpu.setBackground(BG)
  for i, line in ipairs(cmds) do
    gpu.set(math.floor((W - #line) / 2) + 1, 5 + i, line)
  end

  local iy = 5 + #cmds + 2
  gpu.setForeground(ACCENT)
  gpu.set(3, iy, "Key:")

  local keyBuf = ""
  while true do
    local _, _, char, code = event.pull("key_down")

    if code == keyboard.keys.enter then
      if #keyBuf > 0 then
        saveKey(keyBuf)
        return true
      end
    elseif code == BACKSPACE_VAL then
      keyBuf = string.sub(keyBuf, 1, -2)
    elseif code == keyboard.keys.q or code == keyboard.keys.escape then
      return false
    elseif char >= 32 and char < 127 then
      keyBuf = keyBuf .. string.char(char)
    end

    gpu.setBackground(BG)
    gpu.fill(1, iy, W, 1, " ")
    gpu.setForeground(ACCENT)
    gpu.set(3, iy, "Key:")
    gpu.setForeground(TEXT)
    local display = keyBuf
    local maxW = W - 12
    if #display > maxW then
      display = string.sub(display, 1, maxW) .. "..."
    end
    gpu.set(8, iy, display)
  end

  return false
end

-- ══════════════════════════════════════════════════════════════
-- Main
-- ══════════════════════════════════════════════════════════════
function M.run()
  term.setCursorBlink(false)
  loadKey()

  if API_KEY == "" then
    local ok = keySetup()
    if not ok then
      term.clear()
      return true
    end
  end

  messages = {}
  history  = {}
  scroll   = 0
  inputBuf = ""

  table.insert(messages, {
    role = "system",
    content = "You are an AI integrated into AtomOS. Keep responses concise and practical."
  })

  redraw()

  while true do
    local input = readInput()
    if input == nil then break end
    if input == "" then
      redraw()
      goto continue
    end

    table.insert(messages, { role = "user", content = input })
    table.insert(history,  { role = "user", content = input })
    scroll = 999999
    drawStatus("AI is thinking...", ACCENT)
    drawChat()
    drawInput()

    local reply, err = callDeepSeek()

    if reply then
      table.insert(messages, { role = "assistant", content = reply })
      table.insert(history,  { role = "assistant", content = reply })
      scroll = 999999
      drawStatus("Type & Enter to send  |  Q=Exit", TITLE)
    else
      local errMsg = "[Error: " .. err .. "]"
      table.insert(history,  { role = "assistant", content = errMsg })
      scroll = 999999
      drawStatus("Error: " .. err, ERROR_CLR)
    end

    redraw()
    ::continue::
  end

  term.clear()
  return true
end

return M

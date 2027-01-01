-- ra.lua
-- RetroAchievements, casual mode: the requests and replies, written from
-- how rcheevos (RetroAchievements' own client library, MIT) builds them.
-- Pure, so tests/run.lua checks it without a network. The engine can't send
-- these yet: they're POSTs, and a mod only has GET and a fixed agent
-- string (bryanthaboi/gen1recomp#3188). ra_sender.lua waits for that.
--
-- All three go to https://retroachievements.org/dorequest.php as a form:
--   login2            u, p (password) or t (token) -> { User, Token }
--   startsession      u, t, g (game id)
--   awardachievement  u, t, a (achievement id), h = 0 (casual), o (seconds
--                     since the unlock, for one sent late), v (signature:
--                     md5 of id .. user .. "0" [.. id .. o])
-- Replies are JSON: { Success, Error, Code, ... }.
-- ------------------

local RA = {}

RA.URL = "https://retroachievements.org/dorequest.php"
RA.CONTENT_TYPE = "application/x-www-form-urlencoded"

-- ------------------ md5
-- Plain Lua on LuaJIT's bit library, which the sandbox hands every mod.
local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot
local lshift, rshift, rol, tobit = bit.lshift, bit.rshift, bit.rol, bit.tobit

local K, S = {}, {
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
}
for i = 0, 63 do K[i + 1] = tobit(math.floor(math.abs(math.sin(i + 1)) * 2 ^ 32) % 2 ^ 32) end

local function word(s, i)
  local a, b, c, d = s:byte(i, i + 3)
  return bor(a, lshift(b, 8), lshift(c, 16), lshift(d, 24))
end

local function hexLE(n)
  local out = {}
  for i = 0, 3 do out[#out + 1] = ("%02x"):format(band(rshift(n, i * 8), 0xff)) end
  return table.concat(out)
end

function RA.md5(msg)
  msg = tostring(msg)
  local len = #msg
  local bits = len * 8
  msg = msg .. "\128" .. ("\0"):rep((55 - len) % 64)
  -- length in bits, little endian, 64 bits (the high word is 0 for anything we send)
  msg = msg .. string.char(bits % 256, math.floor(bits / 2 ^ 8) % 256,
    math.floor(bits / 2 ^ 16) % 256, math.floor(bits / 2 ^ 24) % 256, 0, 0, 0, 0)
  local a0, b0, c0, d0 = tobit(0x67452301), tobit(0xefcdab89), tobit(0x98badcfe), tobit(0x10325476)
  for chunk = 1, #msg, 64 do
    local M = {}
    for j = 0, 15 do M[j] = word(msg, chunk + j * 4) end
    local a, b, c, d = a0, b0, c0, d0
    for i = 0, 63 do
      local f, g
      if i < 16 then f, g = bor(band(b, c), band(bnot(b), d)), i
      elseif i < 32 then f, g = bor(band(d, b), band(bnot(d), c)), (5 * i + 1) % 16
      elseif i < 48 then f, g = bxor(b, c, d), (3 * i + 5) % 16
      else f, g = bxor(c, bor(b, bnot(d))), (7 * i) % 16 end
      f = tobit(f + a + K[i + 1] + M[g])
      a, d, c = d, c, b
      b = tobit(b + rol(f, S[i + 1]))
    end
    a0, b0, c0, d0 = tobit(a0 + a), tobit(b0 + b), tobit(c0 + c), tobit(d0 + d)
  end
  return hexLE(a0) .. hexLE(b0) .. hexLE(c0) .. hexLE(d0)
end

-- ------------------ json
-- Just enough for RA's replies: objects, arrays, strings, numbers, true,
-- false, null. Returns nil on anything it can't read.
local decode

local function skip(s, i)
  return (s:find("[^ \t\r\n]", i)) or #s + 1
end

local ESC = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function utf8(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
  return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function str(s, i)
  local out, j = {}, i + 1
  while j <= #s do
    local c = s:sub(j, j)
    if c == '"' then return table.concat(out), j + 1 end
    if c == "\\" then
      local e = s:sub(j + 1, j + 1)
      if e == "u" then
        local hex = s:sub(j + 2, j + 5)
        if not hex:match("^%x%x%x%x$") then return nil end
        out[#out + 1] = utf8(tonumber(hex, 16))
        j = j + 6
      elseif ESC[e] then
        out[#out + 1] = ESC[e]
        j = j + 2
      else
        return nil
      end
    else
      out[#out + 1] = c
      j = j + 1
    end
  end
  return nil
end

function decode(s, i)
  i = skip(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    local t = {}
    i = skip(s, i + 1)
    if s:sub(i, i) == "}" then return t, i + 1 end
    while true do
      if s:sub(i, i) ~= '"' then return nil end
      local k
      k, i = str(s, i)
      if not k then return nil end
      i = skip(s, i)
      if s:sub(i, i) ~= ":" then return nil end
      local v
      v, i = decode(s, i + 1)
      if i == nil then return nil end
      t[k] = v
      i = skip(s, i)
      local d = s:sub(i, i)
      if d == "}" then return t, i + 1 end
      if d ~= "," then return nil end
      i = skip(s, i + 1)
    end
  elseif c == "[" then
    local t = {}
    i = skip(s, i + 1)
    if s:sub(i, i) == "]" then return t, i + 1 end
    while true do
      local v
      v, i = decode(s, i)
      if i == nil then return nil end
      t[#t + 1] = v
      i = skip(s, i)
      local d = s:sub(i, i)
      if d == "]" then return t, i + 1 end
      if d ~= "," then return nil end
      i = i + 1
    end
  elseif c == '"' then
    return str(s, i)
  elseif s:sub(i, i + 3) == "true" then return true, i + 4
  elseif s:sub(i, i + 4) == "false" then return false, i + 5
  elseif s:sub(i, i + 3) == "null" then return nil, i + 4
  end
  local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
  if num and num ~= "" and tonumber(num) then return tonumber(num), i + #num end
  return nil
end

function RA.json(s)
  if type(s) ~= "string" then return nil end
  local ok, v, i = pcall(decode, s, 1)
  if not ok or i == nil or skip(s, i) <= #s then return nil end
  return v
end

-- ------------------ requests
local function enc(v)
  return (tostring(v):gsub("[^%w%-%._~]", function(c) return ("%%%02X"):format(c:byte()) end))
end

local function form(pairsList)
  local out = {}
  for _, kv in ipairs(pairsList) do out[#out + 1] = kv[1] .. "=" .. enc(kv[2]) end
  return table.concat(out, "&")
end

-- Each returns { url, body, contentType }, or nil and why.
function RA.login(user, secret)
  if type(user) ~= "string" or user == "" then return nil, "no username" end
  if type(secret) ~= "table" then return nil, "no password or token" end
  local p = { { "r", "login2" }, { "u", user } }
  if type(secret.password) == "string" and secret.password ~= "" then
    p[#p + 1] = { "p", secret.password }
  elseif type(secret.token) == "string" and secret.token ~= "" then
    p[#p + 1] = { "t", secret.token }
  else
    return nil, "no password or token"
  end
  return { url = RA.URL, body = form(p), contentType = RA.CONTENT_TYPE }
end

function RA.startSession(user, token, gameId)
  gameId = tonumber(gameId)
  if not (user and token and gameId and gameId > 0) then return nil, "missing user, token or game" end
  return { url = RA.URL, contentType = RA.CONTENT_TYPE, body = form({
    { "r", "startsession" }, { "u", user }, { "t", token }, { "g", math.floor(gameId) } }) }
end

-- secondsSince: how long ago it was earned; 0 or nil for just now.
function RA.signature(id, user, secondsSince)
  local s = tostring(id) .. user .. "0"
  if secondsSince and secondsSince > 0 then s = s .. tostring(id) .. tostring(secondsSince) end
  return RA.md5(s)
end

function RA.award(user, token, id, secondsSince)
  id = tonumber(id)
  if not (user and token and id and id > 0) then return nil, "missing user, token or id" end
  id = math.floor(id)
  secondsSince = tonumber(secondsSince) and math.max(0, math.floor(secondsSince)) or 0
  local p = { { "r", "awardachievement" }, { "u", user }, { "t", token }, { "a", id }, { "h", 0 } }
  if secondsSince > 0 then p[#p + 1] = { "o", secondsSince } end
  p[#p + 1] = { "v", RA.signature(id, user, secondsSince) }
  return { url = RA.URL, body = form(p), contentType = RA.CONTENT_TYPE }
end

-- ------------------ replies
-- What came back, as one of:
--   { kind = "ok", data }        done (an award already on the account counts)
--   { kind = "signin", message } the token or password is wrong or expired:
--                                stop and sign in again
--   { kind = "refused", message } RA said no to this one: don't retry it
--   { kind = "retry", message }   no reply or a server error: try again later
-- status is the fetch's status ("ok" or "error"); http when the engine has it.
function RA.reply(status, body, http)
  if status ~= "ok" then return { kind = "retry", message = "no connection" } end
  http = tonumber(http)
  if http and (http >= 500 or http == 429) then return { kind = "retry", message = "server busy" } end
  local data = RA.json(body)
  if type(data) ~= "table" then return { kind = "retry", message = "unreadable reply" } end
  if data.Success == true then return { kind = "ok", data = data } end
  local message = type(data.Error) == "string" and data.Error or "refused"
  if message:sub(1, 16) == "User already has" then return { kind = "ok", data = data, already = true } end
  local code = data.Code
  if code == "invalid_credentials" or code == "expired_token" or code == "access_denied" then
    return { kind = "signin", message = message, code = code }
  end
  return { kind = "refused", message = message, code = code }
end

-- Waits between retries, as rcheevos: the first again at once, then 1, 2,
-- 4... seconds, two minutes at most.
function RA.backoff(tries)
  if tries <= 1 then return 0 end
  if tries > 8 then return 120 end
  return 2 ^ (tries - 2)
end

-- ------------------ what's sent
-- A row from recomp_achievements' list() that may go to RA: on the RA
-- list, with RA's ids, earned, and not through a rematch allowance (RA
-- MODE). Custom carts and Extra Credit have no RA set, so never.
-- HeartGold, SoulSilver, Black and White are still a work in progress, so
-- nothing from them is sent yet (RA game ids).
RA.HELD_BACK = { [7212] = true, [39076] = true, [3887] = true, [16211] = true }

function RA.eligible(row)
  return type(row) == "table" and row.unlocked == true and row.official == true
    and row.source == "core" and not row.extra and not row.loose and not row.archived
    and tonumber(row.raId) ~= nil and tonumber(row.raGameId) ~= nil
    and not RA.HELD_BACK[tonumber(row.raGameId)]
end

-- ------------------ sign-in from a file
-- The RetroAchievements sign-in file the launcher imports: our template
-- (ra_signin.txt: username = ..., token = ...), or a config from an
-- emulator the player has signed in with, which keeps the same two things:
--   RetroArch    retroarch.cfg        cheevos_username = "..." / cheevos_token
--   DuckStation  settings.ini         [Cheevos] Username / Token
--   PCSX2        PCSX2.ini            [Achievements] Username / Token
--   Dolphin      RetroAchievements.ini [Achievements] Username / ApiToken
--   RAIntegration RAPrefs_*.cfg (JSON) "Username" / "Token"
-- Returns { user, token } or { user, password }, or nil and why
-- ("file: ..."). A password is read only from our own template (a
-- password line outside any [section]), never from an emulator's file;
-- ra_sender.lua swaps it for a token once.
local USER_KEYS = { username = true, user = true, achievementsusername = true }
local TOKEN_KEYS = { token = true, apitoken = true, achievementstoken = true }

local function validUser(v) return type(v) == "string" and #v >= 2 and #v <= 32 and v:match("^[%w_%.%-]+$") ~= nil end
local function validToken(v) return type(v) == "string" and #v >= 8 and #v <= 64 and v:match("^%w+$") ~= nil end

function RA.signin(text)
  if type(text) ~= "string" or text == "" then return nil, "file: empty" end
  text = text:gsub("^\239\187\191", "") -- a BOM from some editors
  local best = { user = { score = 0 }, token = { score = 0 }, password = { score = 0 } }
  local function offer(kind, value, score)
    if score > best[kind].score then best[kind] = { value = value, score = score } end
  end
  if text:match("^%s*{") then
    local j = RA.json(text)
    if type(j) ~= "table" then return nil, "file: unreadable" end
    for k, v in pairs(j) do
      local key = tostring(k):lower()
      if USER_KEYS[key] and type(v) == "string" then offer("user", v, 2) end
      if TOKEN_KEYS[key] and type(v) == "string" then offer("token", v, 2) end
    end
  else
    local section = ""
    for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
      line = line:match("^%s*(.-)%s*$")
      local sec = line:match("^%[(.-)%]$")
      if sec then
        section = sec:lower()
      elseif line ~= "" and not line:match("^[#;]") then
        local key, value = line:match("^([%w_%.]+)%s*=%s*(.-)$")
        if key then
          key = key:lower()
          value = value:match('^"(.*)"$') or value:match("^'(.*)'$") or value
          -- the RetroAchievements section of an emulator's file beats a
          -- same-named key anywhere else; RetroArch's own names beat both
          local here = (section == "" and 2)
            or ((section:find("cheevo") or section:find("achiev") or section:find("retroach")) and 2) or 0
          if key == "cheevos_username" then offer("user", value, 3)
          elseif key == "cheevos_token" then offer("token", value, 3)
          elseif here > 0 and USER_KEYS[key] then offer("user", value, here)
          elseif here > 0 and TOKEN_KEYS[key] then offer("token", value, here)
          elseif key == "password" and section == "" then offer("password", value, 1) end
        end
      end
    end
  end
  local user, token, password = best.user.value, best.token.value, best.password.value
  if not user or user == "" then return nil, "file: no username" end
  if not validUser(user) then return nil, "file: the username doesn't look right" end
  -- a token wins over a password when both are there
  if token and token ~= "" then
    if not validToken(token) then return nil, "file: the token doesn't look right" end
    return { user = user, token = token }
  end
  if password and password ~= "" then return { user = user, password = password } end
  return nil, "file: no password or token"
end

-- The agent RA asks for (Name/1.2.3 (OS)). The engine writes the agent, so
-- this is what #3188 asks it to send; kept here to test the shape.
function RA.userAgent(modVersion, engineVersion, os)
  local inner = "Gen1Recomp " .. tostring(engineVersion or "?")
  if os and os ~= "" then inner = inner .. "; " .. tostring(os) end
  return ("recomp_achievements_online/%s (%s)"):format(tostring(modVersion or "?"), inner)
end

return RA

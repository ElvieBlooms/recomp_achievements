-- ra_sender.lua
-- Sends casual unlocks to RetroAchievements, one request at a time, the
-- way their own client does: sign in, start a session for the game, then
-- award each unlock, retrying when there's no reply and stopping for good
-- on a refusal. ra.lua builds the requests; this decides when.
--
-- Three things plug in from main.lua, so this runs in tests as it is:
--   transport  the engine's POST: post(req) -> handle | nil, why;
--              poll(handle) -> { status, body, err, http }; release(handle).
--              nil while the engine has none (gen1recomp#3188).
--   vault      where sign-in comes from: credentials() -> { user,
--              password = ... } or { user, token = ... }, or nil and why;
--              keep(user, token) after signing in, so a password is only
--              sent once; forget() when RA turns the token down.
--   store      this save's record: get() -> table, set(table).
-- What it keeps in the save (no secrets): which RA ids went to which
-- account, which RA refused and why, and what's waiting to go.
-- ------------------

local Sender = {}

-- after a sign-in or refusal problem, wait this long before asking again
Sender.RECHECK = 30
-- gap between awards, to be gentle with RA
Sender.GAP = 1

function Sender.new(o)
  local self = setmetatable({
    RA = o.RA, transport = o.transport, vault = o.vault, store = o.store,
    now = o.now or os.clock, clock = o.clock or os.time,
    rows = o.rows or function() return {} end,
    user = nil, token = nil, sessions = {}, current = nil,
    waitUntil = 0, tries = 0, state = "off", message = nil, sentNow = 0,
  }, { __index = Sender })
  return self
end

-- ------------------ the save's record
function Sender:data()
  local d = self.store.get()
  if type(d) ~= "table" then d = {} end
  d.users = type(d.users) == "table" and d.users or {}
  d.pending = type(d.pending) == "table" and d.pending or {}
  return d
end

function Sender:account(d, user)
  local key = tostring(user):lower()
  local a = d.users[key]
  if type(a) ~= "table" then
    a = { sent = {}, refused = {} }
    d.users[key] = a
  end
  a.sent = type(a.sent) == "table" and a.sent or {}
  a.refused = type(a.refused) == "table" and a.refused or {}
  return a
end

local function queued(d, id)
  for _, p in ipairs(d.pending) do
    if p.id == id then return true end
  end
  return false
end

-- Queue a row from recomp_achievements' list() if it can go to RA.
function Sender:add(row, d)
  local RA = self.RA
  if not RA.eligible(row) then return false end
  d = d or self:data()
  local id = math.floor(tonumber(row.raId))
  if queued(d, id) then return false end
  d.pending[#d.pending + 1] = { id = id, g = math.floor(tonumber(row.raGameId)),
                                at = tonumber(row.at) or self.clock() }
  self.store.set(d)
  return true
end

-- A new unlock. Only while RA MODE is on: then it was earned on RA's terms.
function Sender:unlocked(row, raMode)
  if not raMode then return false end
  return self:add(row)
end

-- The first time an account sends from this save: everything already
-- earned that can go (rematch ones are marked and stay out).
function Sender:backfill(d, user)
  local a = self:account(d, user)
  if a.back then return 0 end
  local n = 0
  for _, row in ipairs(self.rows() or {}) do
    if self.RA.eligible(row) then
      local id = math.floor(tonumber(row.raId))
      if not a.sent[tostring(id)] and not a.refused[tostring(id)] and self:add(row, d) then n = n + 1 end
    end
  end
  a.back = true
  self.store.set(d)
  return n
end

-- ------------------ status, for the card (18 characters)
function Sender:line()
  local s = self.state
  if s == "off" then return nil end
  if s == "engine" then return "RA: NEEDS 0.4.14" end
  -- a sign-in file that's there but has no usable username and token
  if s == "signin" then
    return tostring(self.message or ""):match("^file:") and "RA: CHECK FILE" or "RA: SIGN IN"
  end
  if s == "badtoken" then return "RA: SIGN IN AGAIN" end
  local d = self:data()
  local waiting = #d.pending
  if self.current or (s == "sending" and waiting > 0) then return ("RA: SENDING %d"):format(waiting) end
  if s == "retry" then return ("RA: %d WAITING"):format(waiting) end
  if self.sentNow > 0 then return ("RA: %d SENT"):format(self.sentNow) end
  return "RA: SIGNED IN"
end

-- ------------------ one step a frame
function Sender:request(req, kind, item)
  local handle, why = self.transport.post(req)
  if not handle then
    self.state, self.message = "retry", tostring(why or "couldn't send")
    self.tries = self.tries + 1
    self.waitUntil = self.now() + math.max(1, self.RA.backoff(self.tries))
    return
  end
  self.current = { handle = handle, kind = kind, item = item }
end

function Sender:finish(job, result)
  local RA = self.RA
  local r = RA.reply(result.status, result.body, result.http)
  if r.kind == "retry" then
    self.tries = self.tries + 1
    self.state, self.message = "retry", r.message
    self.waitUntil = self.now() + RA.backoff(self.tries)
    return
  end
  self.tries = 0
  if r.kind == "signin" then
    -- the password or token is wrong or expired: nothing more until a new one
    self.user, self.token, self.sessions = nil, nil, {}
    if job.kind == "login" then self.refusedCreds = self.tried end
    pcall(self.vault.forget)
    self.state, self.message = "badtoken", r.message
    self.waitUntil = self.now() + Sender.RECHECK
    return
  end
  if job.kind == "login" then
    if r.kind ~= "ok" or type(r.data.Token) ~= "string" or type(r.data.User) ~= "string" then
      self.state, self.message = "badtoken", r.message or "no token"
      self.waitUntil = self.now() + Sender.RECHECK
      return
    end
    self.user, self.token = r.data.User, r.data.Token
    -- keep the token, never the password
    pcall(self.vault.keep, self.user, self.token)
    self.state = "sending"
    self:backfill(self:data(), self.user)
    return
  end
  if job.kind == "session" then
    -- a refused session still lets awards try; RA says if they can't go
    self.sessions[job.item] = true
    return
  end
  -- an award
  local d = self:data()
  local a = self:account(d, self.user)
  local id = job.item.id
  if r.kind == "ok" then
    a.sent[tostring(id)] = self.clock()
    self.sentNow = self.sentNow + 1
  else
    a.refused[tostring(id)] = tostring(r.message):sub(1, 80)
  end
  for i = #d.pending, 1, -1 do
    if d.pending[i].id == id then table.remove(d.pending, i) end
  end
  self.store.set(d)
  self.waitUntil = self.now() + Sender.GAP
end

-- Called every frame with whether sending is switched on.
function Sender:update(enabled)
  if not enabled then
    self.state = "off"
    return
  end
  if self.current then
    local r = self.transport.poll(self.current.handle) or { status = "error", err = "lost the request" }
    if r.status == "pending" then return end
    pcall(self.transport.release, self.current.handle)
    local job = self.current
    self.current = nil
    self:finish(job, r)
    return
  end
  if not self.transport then
    self.state = "engine"
    return
  end
  if self.now() < self.waitUntil then return end
  if not self.token then
    local creds, why = self.vault.credentials()
    if type(creds) ~= "table" or type(creds.user) ~= "string" or creds.user == "" then
      if self.state ~= "badtoken" then self.state, self.message = "signin", why end
      return
    end
    -- the same details RA already turned down aren't tried again: repeated
    -- failed sign-ins can get an account locked
    local print = self.RA.md5(creds.user .. "\0" .. tostring(creds.password or "") .. "\0" .. tostring(creds.token or ""))
    if print == self.refusedCreds then return end
    local req = self.RA.login(creds.user, creds)
    if not req then self.state = "signin"; return end
    self.state, self.tried = "sending", print
    return self:request(req, "login")
  end
  local d = self:data()
  local a = self:account(d, self.user)
  -- drop what's already gone or been refused for this account
  for i = #d.pending, 1, -1 do
    local key = tostring(d.pending[i].id)
    if a.sent[key] or a.refused[key] then table.remove(d.pending, i) end
  end
  local item = d.pending[1]
  if not item then
    if self.state ~= "badtoken" then self.state = "idle" end
    return
  end
  self.state = "sending"
  if not self.sessions[item.g] then
    return self:request(self.RA.startSession(self.user, self.token, item.g), "session", item.g)
  end
  local since = math.max(0, self.clock() - (tonumber(item.at) or self.clock()))
  -- under a few seconds is "just now", as an emulator would send it
  if since < 5 then since = 0 end
  self:request(self.RA.award(self.user, self.token, item.id, since), "award", item)
end

return Sender

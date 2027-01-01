-- main.lua
-- Recomp Achievements Online. An add-on for recomp_achievements that sends
-- the leaderboard card to the board when you save, so you don't have to
-- copy it out by hand. Everything else (the achievements, the menu, the
-- API other mods use) stays in recomp_achievements, which is why this is a
-- separate mod: leaving it out keeps the main mod fully offline.
--
-- What it sends, to discord/worker.js on Cloudflare: the card's game,
-- trainer name, points, achievements earned, play time, save ID and check
-- code, the Extra Credit lines if that's on, and a random key kept in this
-- save. The key is how the worker knows the save, and what /link ties to
-- a Discord account.
--
-- SEND TO RA (off by default) also sends casual unlocks to
-- RetroAchievements with the player's own account (ra.lua, ra_sender.lua).
-- It needs the engine's POST, which came with 0.4.14 (gen1recomp#3188); on
-- older engines the card says so and nothing goes to RetroAchievements.
-- Sign-in is a file the launcher imports (the ra_signin.txt template filled
-- in, or an emulator's own config), or RA USERNAME and RA TOKEN typed in
-- its mod settings. Either way a connect token, never a password: there's
-- no hidden field for one yet.
--
-- RA BADGES (on by default) downloads RetroAchievements' badge pictures
-- from their public media server for the menu and popups (badges.lua),
-- kept in this save's storage. Only the picture's number is asked for.
-- ------------------

-- The Cloudflare Worker that runs the Discord bot.
local SERVER = "https://recomp-achievements-bot.recomp-achievements-bot.workers.dev"

return function(mod)
  local source = assert(mod:read("client.lua"), "recomp_achievements_online: missing client.lua")
  local Client = assert(load(source, "@" .. mod.id .. "/client.lua"))()
  local RA = assert(load(assert(mod:read("ra.lua")), "@" .. mod.id .. "/ra.lua"))()
  local Sender = assert(load(assert(mod:read("ra_sender.lua")), "@" .. mod.id .. "/ra_sender.lua"))()
  local Badges = assert(load(assert(mod:read("badges.lua")), "@" .. mod.id .. "/badges.lua"))()

  local found = mod.find("recomp_achievements")
  local ach = found and found.exports
  if not (ach and ach.supports and ach.supports("card_note_press")) then
    mod.log:warn("needs recomp_achievements 2.7.1 or newer; nothing will be sent")
    return
  end

  mod.options:define({
    { key = "onlineScores", type = "toggle", label = "ONLINE SCORES", default = true },
    { key = "sendExtra", type = "toggle", label = "SEND EXTRA CREDIT", default = true },
    -- A on the card gets a /link code and shows it until A again. The code
    -- stays hidden until asked for, since it hands the save to whoever uses
    -- it and people share screenshots of the card.
    { key = "linkButton", type = "toggle", label = "LINK CODE ON A", default = true },
    -- casual unlocks to RetroAchievements, with your own account (engine
    -- 0.4.14 or later), signed in with the two rows below
    { key = "raSend", type = "toggle", label = "SEND TO RA", default = false },
    -- typed in the launcher's mod settings, which takes any character; the
    -- in-game naming screen has no digits, so a token can't go in there
    { key = "raUser", type = "text", label = "RA USERNAME", default = "", maxLen = 32 },
    -- used once for a token, then the card asks for it to be cleared
    { key = "raPassword", type = "text", label = "RA PASSWORD", default = "", maxLen = 64 },
    { key = "raToken", type = "text", label = "RA TOKEN", default = "", maxLen = 64 },
    -- RetroAchievements' badge pictures in the menu and popups
    { key = "raBadges", type = "toggle", label = "RA BADGES", default = true },
  })

  -- Status for the card note. Only what this session saw; the save keeps
  -- the key, the last cards sent and whether it's linked. The link code is
  -- never saved: it lasts an hour, so it's asked for again after 50 minutes.
  local state = {}
  local queue, current, lastAt = {}, nil, nil

  local function now()
    local timer = love and love.timer
    return timer and timer.getTime and timer.getTime() or os.clock()
  end

  local sender
  local function reset()
    if current then pcall(mod.fetch.cancel, mod.fetch, current.handle) end
    queue, current = {}, nil
    state = { linked = mod.save:get("linked", false) == true }
    if sender then sender.sentNow, sender.sessions = 0, {} end
  end

  local CODE_LIFE = 50 * 60
  local send, sendCode

  local function codeFresh()
    return state.code and state.codeAt and now() - state.codeAt < CODE_LIFE
  end

  -- ------------------ RetroAchievements
  -- The engine's POST (0.4.14, gen1recomp#3188): mod.fetch:request. Only
  -- engines with POST have it, so its absence is the check. A 4xx reply
  -- still polls "ok" with its code, which is where RA puts its reasons.
  -- Nothing here falls back to GET: a sign-in must never go in a URL. The
  -- engine writes the User-Agent RA asks for:
  -- recomp_achievements_online/<version> (Gen1Recomp <engine>; <OS>).
  local function raTransport()
    local f = mod.fetch
    if type(f) ~= "table" or type(f.request) ~= "function" then return nil end
    return {
      post = function(req)
        if not f:available() then return nil, "no network" end
        return f:request(req.url, { method = "POST", body = req.body,
          contentType = req.contentType, accept = "application/json", maxSeconds = 20 })
      end,
      poll = function(handle)
        local r = f:poll(handle)
        if type(r) == "table" then r.http = r.code end
        return r
      end,
      release = function(handle) return f:release(handle) end,
    }
  end
  local function trimmed(v)
    return type(v) == "string" and v:match("^%s*(.-)%s*$") or ""
  end
  -- Where the sign-in comes from, in this order:
  --   1. RA SIGN IN on the START menu: the core mod's sign-in screen hands
  --      us a username and password, held in memory until it's used once
  --   2. the token kept from an earlier sign-in, in mod.cache: this device
  --      only, never in a save, and never a password
  --   3. RA USERNAME with RA PASSWORD or RA TOKEN typed in the launcher
  --   4. the imported sign-in file (ra_signin in the manifest)
  -- A password from 3 or 4 is swapped for a token once and then not used
  -- again; the add-on can't clear the launcher field or delete the import,
  -- so the card asks the player to (RA: CLEAR PASSWORD). A masked field from
  -- the engine (mod.credentials, as asked in #3188) would come first.
  local TOKEN_KEY = "ra/signin"
  local prompted -- { user, password } from the sign-in screen, used once
  local held -- the token when mod.cache isn't there (older engines)
  local function importedSignin()
    local imp = mod.imports
    if type(imp) ~= "table" or type(imp.info) ~= "function" then return nil, "no imports on this engine" end
    local info = imp:info("ra_signin")
    if type(info) ~= "table" or not tonumber(info.size) then
      return nil, "RA SIGN IN on the START menu, a sign-in file, or the launcher fields"
    end
    local text, err = imp:read("ra_signin", 0, math.min(tonumber(info.size), 1048576))
    if not text then return nil, err end
    return RA.signin(text)
  end
  local function configured()
    local user = trimmed(mod.options:get("raUser"))
    local password, token = trimmed(mod.options:get("raPassword")), trimmed(mod.options:get("raToken"))
    if user ~= "" and token ~= "" then return { user = user, token = token } end
    if user ~= "" and password ~= "" then return { user = user, password = password } end
    local ok, creds, why = pcall(importedSignin)
    if ok and creds then return creds end
    return nil, ok and why or "couldn't read the sign-in file"
  end
  local function cache()
    local c = mod.cache
    return type(c) == "table" and type(c.read) == "function" and c or nil
  end
  local function kept()
    local c = cache()
    if not c then return held end
    local ok, body = pcall(c.read, c, TOKEN_KEY)
    if not ok or type(body) ~= "string" then return nil end
    local user, token = body:match("^([^\n]+)\n(%w+)%s*$")
    return user and { user = user, token = token } or nil
  end
  local function sameUser(a, b) return tostring(a):lower() == tostring(b):lower() end
  local function raVault()
    local c = mod.credentials
    if type(c) == "table" and type(c.get) == "function" then
      return {
        credentials = function() return c:get("retroachievements") end,
        keep = function(user, token)
          if type(c.set) == "function" then c:set("retroachievements", { user = user, token = token }) end
        end,
        forget = function()
          if type(c.clear) == "function" then c:clear("retroachievements") end
        end,
      }
    end
    return {
      credentials = function()
        if prompted then
          local p = prompted
          prompted = nil
          return p
        end
        local setUp = configured()
        local k = kept()
        -- the kept token, unless the player has since set up another account
        if k and not (setUp and not sameUser(setUp.user, k.user)) then return k end
        if setUp then return setUp end
        return nil, select(2, configured())
      end,
      keep = function(user, token)
        local c2 = cache()
        if c2 then pcall(c2.write, c2, TOKEN_KEY, user .. "\n" .. token .. "\n") else held = { user = user, token = token } end
      end,
      forget = function()
        local c2 = cache()
        if c2 and type(c2.delete) == "function" then pcall(c2.delete, c2, TOKEN_KEY) end
        held = nil
      end,
    }
  end
  -- A password still in the launcher field or the imported file after its
  -- token is kept: the card asks for it to be removed.
  local function passwordLeft()
    local k = kept()
    if not k then return false end
    local setUp = configured()
    return setUp ~= nil and setUp.password ~= nil and sameUser(setUp.user, k.user)
  end
  sender = Sender.new({
    RA = RA, transport = raTransport(), vault = raVault(),
    store = { get = function() return mod.save:get("ra") end, set = function(t) mod.save:set("ra", t) end },
    now = now, clock = os.time,
    rows = function() return ach.list({ source = "core", unlocked = true }) end,
  })
  local function raOn()
    return mod.options:get("raSend") == true and ach.currentGame() ~= nil
  end
  if ach.supports("ra_mode") then
    mod.events:on(ach.events.unlocked, function(ev)
      if type(ev) ~= "table" or not raOn() then return end
      local row = ach.get(ev.key)
      if type(row) == "table" then pcall(sender.unlocked, sender, row, ev.raMode == true) end
    end)
  end

  -- RA SIGN IN on the START menu, while SEND TO RA is on and there's no
  -- working token. The core mod's screen asks for a username and password;
  -- the password is used once for a token and then dropped.
  local function needsSignIn()
    return raOn() and not sender.token and not sender.current
      and (sender.state == "signin" or sender.state == "badtoken")
  end
  if ach.supports("sign_in") then
    mod.hooks:wrap("ui.start_menu.items", function(nextFn, game, items)
      items = nextFn(game, items)
      if type(items) ~= "table" or not needsSignIn() then return items end
      local k = kept()
      local prefill = trimmed(mod.options:get("raUser"))
      if prefill == "" and k then prefill = k.user end
      mod.ui.insertBefore(items, "OPTION", {
        -- Gen 1/2 START boxes widen past 7 letters
        label = (mod.generation or 1) >= 3 and "RA SIGN IN" or "SIGN IN",
        desc = { "Sign in", "to RA" },
        onSelect = function()
          ach.promptSignIn(mod, {
            title = "RetroAchievements",
            note = "Your password is used once to sign in and isn't kept.",
            user = prefill,
            onDone = function(user, password)
              prompted = { user = user, password = password }
              -- a fresh try, even with details RA turned down before
              sender.refusedCreds, sender.waitUntil = nil, 0
            end,
          })
        end,
      })
      return items
    end)
  end

  -- ------------------ badges
  local lastGame -- the engine's game, for this save's storage
  local badges = Badges.new({
    now = now,
    fetch = {
      get = function(url)
        if not mod.fetch:available() then return nil end
        return mod.fetch:get(url, { accept = "image/png", maxSeconds = 20 })
      end,
      poll = function(h) return mod.fetch:poll(h) end,
      release = function(h) return mod.fetch:release(h) end,
    },
    decode = function(bytes)
      local data = love.data.newByteData(bytes)
      local img = love.graphics.newImage(love.image.newImageData(data))
      img:setFilter("linear", "linear")
      return img
    end,
    cache = {
      read = function(key)
        if not (lastGame and mod.storage) then return nil end
        return mod.storage:readBytes(lastGame, key)
      end,
      write = function(key, bytes)
        if lastGame and mod.storage then mod.storage:writeBytes(lastGame, key, bytes) end
      end,
    },
  })
  local function badgesOn() return mod.options:get("raBadges") ~= false end
  if ach.supports("badges") then
    ach.setBadges(mod, function(id)
      if not badgesOn() then return nil end
      return badges:image(id)
    end)
  end
  local function prefetch()
    if badgesOn() and ach.supports("badges") and ach.currentGame() then
      pcall(badges.prefetch, badges, ach.list({ source = "core" }))
    end
  end

  ach.addCardNote(mod, function()
    state.off = mod.options:get("onlineScores") == false
    state.button = mod.options:get("linkButton") ~= false
    local lines = Client.note(state)
    local ra = raOn() and sender:line()
    if ra and not sender.current and passwordLeft() then ra = "RA: CLEAR PASSWORD" end
    if ra and #lines < 3 then lines[#lines + 1] = ra end
    return lines
  end, {
    onPress = function()
      if mod.options:get("onlineScores") == false or mod.options:get("linkButton") == false then
        return false
      end
      if state.error or not state.reveal then
        state.reveal, state.error = true, nil
        if not codeFresh() then state.code = nil; pcall(sendCode) end
      else
        state.reveal = false
      end
      return true
    end,
  })

  local function startNext()
    local job = table.remove(queue, 1)
    if not job and state.wantCode then
      state.wantCode = false
      pcall(sendCode)
      return
    end
    if not job then state.sending = false; return end
    local handle, why = mod.fetch:get(job.url, { accept = "text/plain", maxSeconds = 20 })
    if not handle then
      state.sending, state.error = false, tostring(why or "couldn't send")
      queue = {}
      return
    end
    job.handle = handle
    current = job
  end

  local function finish(job, result)
    current = nil
    local reply = result.status == "ok" and Client.reply(result.body)
      or { ok = false, message = result.err or "no connection" }
    if not reply.ok then
      state.error = reply.message
      queue, state.wantCode = {}, false
      state.sending = false
      return
    end
    -- remembered in the save, so an unchanged card isn't sent again
    mod.save:set(job.saveKey, job.code)
    state.sent, state.error = true, nil
    state.linked = reply.linked
    mod.save:set("linked", reply.linked)
    if job.link then
      state.code, state.codeAt = reply.code, now()
      state.noCodes = reply.code == nil
    end
    startNext()
  end

  local function getKey()
    local key = mod.save:get("key")
    if not Client.validKey(key) then
      local rand = love and love.math and love.math.random
      if not rand then
        -- plain math.random starts from the same seed for everyone
        math.randomseed(os.time() + math.floor(now() * 1000))
        rand = math.random
      end
      key = Client.newKey(rand)
      mod.save:set("key", key)
      -- only kept once the game saves; the card says so next to a code
      state.keyUnsaved = true
    end
    return key
  end

  -- A on the card: send the card now, asking for a code, whatever changed.
  function sendCode()
    if current or #queue > 0 then state.wantCode = true; return end
    if not mod.fetch:available() then state.error = "no network"; return end
    local card = ach.leaderboardCard()
    if not Client.wants(card, nil) then state.error = "earn one first"; return end
    local key = getKey()
    queue[1] = { url = Client.scoreUrl(SERVER, key, card, true), saveKey = "lastScore",
                 code = card.code, link = true }
    state.sending, state.error = true, nil
    startNext()
  end

  function send()
    if mod.options:get("onlineScores") == false then return end
    if current or #queue > 0 then return end
    if lastAt and now() - lastAt < Client.MIN_GAP then return end
    if not mod.fetch:available() then state.error = "no network"; return end
    local key = getKey()
    local card = ach.leaderboardCard()
    if Client.wants(card, mod.save:get("lastScore")) then
      queue[#queue + 1] = { url = Client.scoreUrl(SERVER, key, card), saveKey = "lastScore", code = card.code }
    end
    if mod.options:get("sendExtra") ~= false then
      local extra = ach.extraCard()
      if Client.wants(extra, mod.save:get("lastExtra")) then
        queue[#queue + 1] = { url = Client.extraUrl(SERVER, key, extra), saveKey = "lastExtra", code = extra.code }
      end
    end
    if #queue == 0 then return end
    lastAt = now()
    state.sending, state.error = true, nil
    startNext()
  end

  mod.events:on("save.loaded", function() reset(); prefetch() end)
  mod.events:on("save.created", function() reset(); prefetch() end)
  -- Just before the file is written, so a new key goes into this save. The
  -- reply comes later, so the codes it confirms ride on the next save.
  mod.events:on("save.writing", function()
    state.keyUnsaved = nil
    pcall(send)
  end)

  mod.hooks:wrap("core.update", function(nextFn, game, dt, ...)
    local result = nextFn(game, dt, ...)
    lastGame = game
    if ach.supports("ra_mode") then pcall(sender.update, sender, raOn()) end
    if badgesOn() and ach.supports("badges") then pcall(badges.update, badges) end
    if current then
      local r = mod.fetch:poll(current.handle) or { status = "error", err = "lost the request" }
      if r.status ~= "pending" then
        pcall(mod.fetch.release, mod.fetch, current.handle)
        finish(current, r)
      end
    end
    return result
  end)

  reset()
end

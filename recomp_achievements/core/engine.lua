-- core/engine.lua
-- The award path. Every unlock and progress change, from our own rules or
-- from another mod, goes through Engine:award or Engine:setProgress, so
-- checks, saving, popups and broadcast events always agree.
--
--   gameplay event --> rule test --> Engine:award --> ledger (save)
--                                                 \-> toast (popup)
--                                                 \-> mod.<id>.unlocked event
--
-- It hooks Gen1Recomp's save.*, battle.* and other gameplay events, plus
-- the core.update hook. It reads game state through the adapter and
-- writes only to the ledger, never to the game's own data.
--
-- Rule kinds (see rules/gen1.lua):
--   "state": a check over lasting game state (badges, flags, Pokédex
--     count). Re-run whenever something might have changed and once on
--     load, which is how an old save gets credit ("backfill").
--   "event": reacts to one engine event (a catch, an evolution, a trainer
--     win). Can't be backfilled, since there's no proof it happened.
--     Returning a number adds to a counter towards `goal`.
--   "tracker": keeps notes across several events in one play session.
--
-- Between save.loading and save.loaded the old save is going away, so
-- nothing may be awarded. `self.active` guards that gap and the title screen.
-- ------------------

local Engine = {}
Engine.__index = Engine

local EVENT_PREFIX = "mod.recomp_achievements."

-- Engine events that might change lasting state. Each one marks the state
-- rules dirty, and the check runs once on the next frame. A burst of flag
-- changes in one script then costs one check, read after the script is done.
local DIRTY_EVENTS = {
  "flag.changed", "battle.ended", "map.entered", "script.ended",
  "pokemon.caught", "pokemon.evolved", "pokemon.received", "trade.completed",
  "pokemon.level_up", "screen.popped", "world.interacted",
}
-- Some changes have no event (slot machine coins, a mart purchase, a flag
-- a script writes directly), so state rules also re-run on a slow timer.
local RECHECK_SECONDS = 5

function Engine.new(opts)
  local self = setmetatable({}, Engine)
  self.mod = opts.mod
  self.util = opts.util
  self.ledger = opts.ledger
  self.registry = opts.registry
  self.toast = opts.toast
  self.rules = {}          -- core rules by id
  self.stateRules = {}     -- ordered list of state rules
  self.eventRules = {}     -- engine event name -> list of rules
  self.trackers = {}       -- ordered list of trackers
  self.trackerEvents = {}  -- engine event name -> list of trackers
  self.map = nil           -- current map id, from map.entered
  self.adapter = nil
  self.active = false      -- a real save is attached
  self.game = nil          -- running version id: "red", "blue", ...
  self.dirty = false
  self.battle = nil        -- notes from battle.started, read at battle.ended
  return self
end

function Engine:log(fmt, ...)
  if self.mod.options:get("debug") then self.mod.log:info(fmt, ...) end
end

function Engine:setAdapter(adapter)
  self.adapter = adapter
end

-- ------------------ cart lists
-- The running custom cart's id, or nil for the plain game. Read from the
-- engine each time (engine_internals), since the cart is chosen before a
-- save loads and never changes under one.
function Engine:cartId()
  local ok, SaveData = pcall(require, "src.core.SaveData")
  if not (ok and type(SaveData) == "table" and type(SaveData.getCart) == "function") then return nil end
  local okCart, cart = pcall(SaveData.getCart)
  return okCart and type(cart) == "string" and cart or nil
end

-- The cart's own list when one is running and declared one for this
-- version (Registry:addList), else nil.
function Engine:activeList()
  if not self.game then return nil end
  return self.registry:listFor(self:cartId(), self.game)
end

-- A core rule that tracks an RA entry here. On a cart with its own list
-- these step aside: that cart isn't the game RA's list is for.
function Engine:tracksRa(def)
  return def.source == "core" and not def.extra and self.registry:raIdFor(def, self.game) ~= nil
end

-- A cart list's entry outside its cart: it only exists there.
function Engine:offItsCart(def)
  if def.source == "core" then return false end
  local own = self.registry.listOf[def.provider]
  if not own then return false end
  local list = self:activeList()
  return not (list and list.provider == def.provider)
end

-- Where a check's result goes: its own key, or on a cart with its own list
-- the list entry that borrows it (`uses`). nil when it has nowhere to go
-- here (an RA-linked rule nobody on this cart's list borrows).
function Engine:targetKey(def)
  if def.source ~= "core" then return def.key end
  local list = self:activeList()
  if not list then return def.key end
  local by = self.registry.borrows[def.key]
  local borrower = by and by[list.provider]
  if borrower then return borrower end
  if self:tracksRa(def) then return nil end
  return def.key
end

-- Award/progress take a key; a core key on a cart whose list borrows it
-- goes to the borrower.
function Engine:resolve(key)
  local def = self.registry:get(key)
  if not def or def.source ~= "core" then return key end
  return self:targetKey(def) or key
end

-- ------------------ core rules
function Engine:addRule(rule)
  local def, code, message = self.registry:add("core", "core", rule)
  if not def then
    -- A broken built-in rule is our bug: log it and carry on.
    self.mod.log:error("core rule %s rejected: %s %s", tostring(rule.id), code, message)
    return
  end
  local entry = { def = def, rule = rule }
  self.rules[rule.id] = entry
  -- Event rules and trackers can also have a state `check`, proof read
  -- from the save, so an old save gets credit too.
  if rule.kind ~= "state" and type(rule.check) == "function" then
    self.stateRules[#self.stateRules + 1] = entry
  end
  if rule.kind == "state" then
    self.stateRules[#self.stateRules + 1] = entry
  elseif rule.kind == "event" then
    local list = self.eventRules[rule.on]
    if not list then list = {}; self.eventRules[rule.on] = list end
    list[#list + 1] = entry
  elseif rule.kind == "tracker" then
    -- A tracker keeps notes in memory for this play session and reacts to
    -- several events. Loading or creating a save clears them, so "without
    -- resetting" goals come for free.
    --   rule.init(state, facts, ctx)               optional
    --   rule.on[eventName](state, ev, facts, ctx)  -> true | number | nil
    entry.state = {}
    self.trackers[#self.trackers + 1] = entry
    for name in pairs(rule.on or {}) do
      local list = self.trackerEvents[name]
      if not list then list = {}; self.trackerEvents[name] = list end
      list[#list + 1] = entry
    end
  else
    self.mod.log:error("core rule %s has unknown kind %s", rule.id, tostring(rule.kind))
  end
end

-- ------------------ award path

-- Why an award may be refused. API callers get these as error codes.
function Engine:canAward(key)
  if not self.active or not self.game then return false, "no_save" end
  local def = self.registry:get(key)
  if not def then return false, "unknown_id" end
  if not self.registry.appliesTo(def, self.game) then return false, "wrong_game" end
  if def.extra and not self:extrasOn() then return false, "disabled" end
  if self:tracksRa(def) and self:activeList() then return false, "replaced" end
  if self:offItsCart(def) then return false, "wrong_cart" end
  return true, def
end

-- Extras are our own bonus achievements, not on RA's lists (Seasoned
-- Battler, say). Players can turn them off; earned ones aren't deleted.
function Engine:extrasOn()
  return self.mod.options:get("extras") ~= false
end

-- Title, description and points to show on the running game.
function Engine:display(def)
  return self.registry:display(def, self.game)
end

-- opts.how    "event" | "backfill" | "api"
-- opts.silent true skips the popup; backfill shows its own summary
function Engine:award(key, opts)
  opts = opts or {}
  key = self:resolve(key)
  local ok, def = self:canAward(key)
  if not ok then return false, def end
  if self.ledger:isUnlocked(key) then return false, "already_unlocked" end
  local shown = self:display(def)
  local wrote = self.ledger:unlock(self.game, key, {
    how = opts.how, source = def.source, title = shown.title,
    pt = self:playTime(), loose = opts.loose,
  })
  if not wrote then return false, "already_unlocked" end
  self:log("unlocked %s (%s)", key, opts.how or "event")
  -- Popup only once the record exists: the save is the proof, not the popup.
  if not opts.silent then self.toast:push(def, shown) end
  self:broadcast("unlocked", {
    key = key, id = def.id, source = def.source, provider = def.provider,
    title = shown.title, points = shown.points, how = opts.how or "event",
    official = shown.official, raId = shown.raId, raGameId = shown.raGameId,
    loose = opts.loose == true or nil,
    -- RA MODE was on when it was earned (Recomp Achievements Online sends
    -- only those to RetroAchievements)
    raMode = self.strict and self.strict() == true or nil,
  })
  return true
end

-- Whether a step forward gets a progress popup. Never during backfill or
-- for hidden ones (it would spoil them). Big or percent goals only pop up
-- every tenth of the way, so a step counter doesn't chatter.
function Engine:showsProgress(def, before, value, opts)
  opts = opts or {}
  if opts.silent or opts.how == "backfill" or not self.toast.pushProgress then return false end
  if def.hidden and not self.mod.options:get("showHidden") then return false end
  if def.extra and self.mod.options:get("extras") == false then return false end
  if def.unit == "PCT" or def.goal > 400 then
    local step = def.goal / 10
    return math.floor(value / step) > math.floor(before / step)
  end
  return true
end

-- Set progress to a value, clamped to 0..goal. Reaching the goal awards it.
function Engine:setProgress(key, value, opts)
  key = self:resolve(key)
  local ok, def = self:canAward(key)
  if not ok then return false, def end
  if self.ledger:isUnlocked(key) then return false, "already_unlocked" end
  if not def.goal then return false, "no_goal" end
  if type(value) ~= "number" or value ~= value then return false, "invalid_value" end
  value = self.util.clamp(math.floor(value), 0, def.goal)
  local before = self.ledger:progress(key)
  if value >= def.goal then return self:award(key, opts) end
  if value == before then return true end
  self.ledger:setProgress(self.game, key, value)
  if value > before and self:showsProgress(def, before, value, opts) then
    self.toast:pushProgress(def, self:display(def), value, def.goal)
  end
  self:broadcast("progress", {
    key = key, id = def.id, source = def.source, provider = def.provider,
    value = value, goal = def.goal,
  })
  return true
end

function Engine:addProgress(key, by, opts)
  key = self:resolve(key)
  local ok, why = self:canAward(key)
  if not ok then return false, why end
  if self.ledger:isUnlocked(key) then return false, "already_unlocked" end
  if type(by) ~= "number" or by ~= by or by < 0 then return false, "invalid_value" end
  return self:setProgress(key, self.ledger:progress(key) + by, opts)
end

-- Custom events other mods can listen to with
--   mod.events:on("mod.recomp_achievements.unlocked", fn)
-- Payloads are plain copies, so listeners can't change our state.
function Engine:broadcast(name, payload)
  local ok, err = pcall(self.mod.events.emit, self.mod.events,
    EVENT_PREFIX .. name, self.util.plain(payload))
  if not ok then self.mod.log:warn("broadcast %s failed: %s", name, tostring(err)) end
end

-- ------------------ rule checks

-- Run one rule function inside pcall so a buggy rule can't crash the game.
-- Returns the rule's result, or nil on error.
function Engine:try(entry, fn, ...)
  local ok, result = pcall(fn, ...)
  if not ok then
    self.mod.log:warn("rule %s failed: %s", entry.def.id, tostring(result))
    return nil
  end
  return result
end

-- Check every state rule against the save. Returns how many unlocked.
function Engine:evaluateState(how, silent)
  if not (self.active and self.adapter) then return 0 end
  local facts = self.adapter:facts()
  local unlocked = 0
  for _, entry in ipairs(self.stateRules) do
    local def = entry.def
    local key = self:targetKey(def)
    if key and self.registry.appliesTo(def, self.game) and not self.ledger:isUnlocked(key) then
      local result = self:try(entry, entry.rule.check, facts, self.game)
      if result == true then
        if self:award(key, { how = how, silent = silent }) then unlocked = unlocked + 1 end
      elseif type(result) == "number" and def.goal then
        local wasUnlocked = self.ledger:isUnlocked(key)
        self:setProgress(key, result, { how = how, silent = silent })
        if not wasUnlocked and self.ledger:isUnlocked(key) then unlocked = unlocked + 1 end
      end
    end
  end
  self.dirty = false
  return unlocked
end

-- strict: RA MODE is on. A rule with an allowance beyond RetroAchievements'
-- wording (a rematch from another mod) refuses it then, and otherwise sets
-- ctx.loose when it awards through one, so the record says so.
function Engine:context()
  return { battle = self.battle, lastBattle = self.lastBattle, game = self.game,
           map = self.map, engine = self, strict = self.strict and self.strict() == true or false }
end

-- Act on a rule's result: true awards, a number is progress.
-- Event rules add to it; trackers set it outright.
function Engine:apply(def, result, additive, ctx)
  local key = self:targetKey(def)
  if not key then return end
  if result == true then
    self:award(key, { how = "event", loose = ctx and ctx.loose })
  elseif type(result) == "number" and def.goal then
    if additive then
      if result > 0 then self:addProgress(key, result, { how = "event" }) end
    else
      self:setProgress(key, result, { how = "event" })
    end
  end
end

function Engine:resetTrackers()
  local facts = self.adapter and self.adapter:facts()
  local ctx = self:context()
  for _, entry in ipairs(self.trackers) do
    entry.state = {}
    if entry.rule.init and facts then
      self:try(entry, entry.rule.init, entry.state, facts, ctx)
    end
  end
end

-- Runs event rules and trackers with the engine event's payload.
function Engine:dispatch(name, payload)
  if not (self.active and self.adapter) then return end
  local trackers = self.trackerEvents[name]
  if trackers then
    -- facts and ctx are built only when needed, so per-frame trackers
    -- that don't apply or are already earned cost nothing
    local facts, ctx
    for _, entry in ipairs(trackers) do
      local def = entry.def
      local key = self:targetKey(def)
      if key and self.registry.appliesTo(def, self.game) and not self.ledger:isUnlocked(key) then
        facts = facts or self.adapter:facts()
        ctx = ctx or self:context()
        ctx.loose = nil
        local result = self:try(entry, entry.rule.on[name], entry.state, payload, facts, ctx)
        self:apply(def, result, false, ctx)
      end
    end
  end
  local list = self.eventRules[name]
  if not list then return end
  local facts = self.adapter:facts()
  local ctx = self:context()
  for _, entry in ipairs(list) do
    local def = entry.def
    local key = self:targetKey(def)
    if key and self.registry.appliesTo(def, self.game) and not self.ledger:isUnlocked(key) then
      ctx.loose = nil
      local result = self:try(entry, entry.rule.test, payload, facts, ctx)
      self:apply(def, result, true, ctx)
    end
  end
end

-- After a save loads, quietly credit what it has already done, then show
-- one summary popup instead of a burst of twenty.
function Engine:reconcile()
  local n = self:evaluateState("backfill", true)
  if n == 1 then
    -- just one reads better as a normal popup
    local newest, newestAt
    local data = self.ledger:peek()
    for key, record in pairs(data and data.unlocked or {}) do
      if record.how == "backfill" and (not newestAt or (record.at or 0) >= newestAt) then
        newest, newestAt = key, record.at or 0
      end
    end
    local def = newest and self.registry:get(newest)
    if def then self.toast:push(def, self:display(def)) end
  elseif n > 1 then
    self.toast:pushSummary(n)
  end
  return n
end

-- ------------------ save context
function Engine:attach(how)
  self.game = self.adapter and self.adapter:version() or nil
  self.active = self.game ~= nil
  self.battle = nil
  self.toast:clear()
  if not self.active then return end
  local data = self.ledger:get(self.game) -- create, migrate and repair now, not mid-award
  self:dropNewGameMisfires(data)
  local save = self.adapter and self.adapter:save()
  self.map = save and save.player and save.player.map or nil
  self.lastBattle = nil
  self:resetTrackers()
  self:log("attached to %s save (%s)", self.game, how)
  -- Backfill first, so providers listening for "ready" see a ledger that
  -- already matches this save.
  if how ~= "created" then self:reconcile() end
  self:broadcast("ready", { game = self.game, how = how })
end

-- 2.0.0 to 2.1.0 unlocked these Gen 2 achievements at New Game, because
-- the opening script sets their flags. None can really be earned in the
-- first half hour, so those records move to quarantine (kept, not deleted)
-- and can be earned again properly.
Engine.NEW_GAME_MISFIRES = {
  ["core:g2o_machine_part"] = true,
  ["core:g2o_suicune_42"] = true,
  ["core:g2o_suicune_36"] = true,
}

function Engine:dropNewGameMisfires(data)
  if type(data) ~= "table" or type(data.unlocked) ~= "table" then return end
  for key in pairs(Engine.NEW_GAME_MISFIRES) do
    local rec = data.unlocked[key]
    if type(rec) == "table" and rec.how == "event" and tonumber(rec.pt) and tonumber(rec.pt) < 1800 then
      data.quarantine = type(data.quarantine) == "table" and data.quarantine or {}
      rec.dropped = "unlocked at New Game by mistake"
      data.quarantine[key] = rec
      data.unlocked[key] = nil
      self:log("removed %s: it fired at New Game", key)
    end
  end
end

function Engine:detach()
  self.active = false
  self.battle = nil
end

-- ------------------ engine events and hooks
function Engine:wire()
  local mod, events = self.mod, self.mod.events

  -- At boot the engine makes a throwaway save for the title screen and
  -- fires save.created for it before game.ready (src/core/Game.lua:99-121).
  -- We ignore that one; save.created after game.ready is a real New Game.
  events:on("game.ready", function() self.booted = true end)
  events:on("save.loading", function() self:detach() end)
  -- Pass the event's own save to the adapter too, since on Gen 3
  -- mod.game.save can still be unset when save.loaded fires.
  local function seen(ev)
    if self.adapter and type(ev) == "table" and type(ev.save) == "table" then
      self.adapter.eventSave = ev.save
    end
  end
  events:on("save.loaded", function(ev) seen(ev); self:attach("loaded") end)
  events:on("save.created", function(ev)
    if self.booted then seen(ev); self:attach("created") else self:detach() end
  end)
  -- checkpoint.restored can rewind the save, ledger included. Drop queued
  -- popups, since they may be for unlocks that no longer exist, and re-check.
  events:on("checkpoint.restored", function()
    self.toast:clear()
    self.battle = nil
    if self.active then self.dirty = true; self:resetTrackers() end
  end)
  -- Run any pending state check on save.writing, so an unlock earned this
  -- frame makes it into the file.
  events:on("save.writing", function()
    if self.active and self.dirty then self:evaluateState("event", false) end
  end)

  for _, name in ipairs(DIRTY_EVENTS) do
    events:on(name, function() if self.active then self.dirty = true end end)
  end

  -- ------------------ battle notes
  -- battle.ended only says win or lose, so we keep notes from the start of
  -- the fight for challenge rules to read through ctx.battle:
  --   kind, trainerId ("OPP_BROCK"), species and level (wild), style
  --   ("shift" or "set"), partyAtStart, partyMaxAtStart,
  --   playerFainted (count), movesUsed (count), itemsUsed (true or false,
  --   set at the end by comparing the bag before and after)
  events:on("battle.started", function(ev)
    ev = ev or {}
    local adapter = self.adapter
    -- Gen 2 reports each battle twice: keep the first and take the
    -- trainer from whichever copy has it.
    local info = adapter and adapter.battleInfo and adapter:battleInfo(ev) or {}
    if info.key ~= nil and self.battle and self.battle.key == info.key then
      self.battle.trainerId = self.battle.trainerId or info.trainerId
      return
    end
    local party = adapter and adapter.partySnapshot and adapter:partySnapshot() or {}
    local maxLevel = 0
    for _, m in ipairs(party) do if (m.level or 0) > maxLevel then maxLevel = m.level end end
    local facts = adapter and adapter:facts()
    -- the player's lead Pokémon, read off the raw battle object
    local raw = type(ev.battle) == "table" and ev.battle or nil
    local lead = raw and type(raw.player) == "table" and type(raw.player.mon) == "table"
      and raw.player.mon.species or nil
    self.battle = {
      key = info.key,
      kind = ev.kind, trainerId = info.trainerName or ev.trainerId or info.trainerId, species = ev.species, level = ev.level,
      style = facts and facts.battleStyle and facts.battleStyle() or nil,
      partyAtStart = party, partyMaxAtStart = maxLevel,
      bagAtStart = adapter and adapter.bagSnapshot and adapter:bagSnapshot() or nil,
      playerFainted = 0, movesUsed = 0, map = self.map,
      used = lead and { lead } or {}, -- species the player sent out
      payDay = 0,
    }
    for k, v in pairs(info.extra or {}) do self.battle[k] = v end
    self:dispatch("battle.started", ev)
  end)
  if mod:supports("events", "battle.fainted") then
    events:on("battle.fainted", function(ev)
      local b, who = self.battle, ev and ev.battler
      if b and type(who) == "table" and (who.side == "player" or who.isPlayer == true) then
        b.playerFainted = b.playerFainted + 1
      end
    end)
  end
  if mod:supports("events", "battle.move_used") then
    events:on("battle.move_used", function(ev)
      local b, user = self.battle, ev and ev.user
      if b and type(user) == "table" and (user.side == "player" or user.isPlayer == true) then
        b.movesUsed = b.movesUsed + 1
      end
    end)
  end
  if mod:supports("events", "battle.battler_switched") then
    events:on("battle.battler_switched", function(ev)
      local b, who = self.battle, ev and ev.battler
      if b and type(who) == "table" and (who.side == "player" or who.isPlayer == true)
          and who.species then
        b.used[#b.used + 1] = who.species
      end
    end)
  end
  if mod:supports("events", "battle.turn_ended") then
    events:on("battle.turn_ended", function(ev)
      local b, raw = self.battle, ev and ev.battle
      if b and type(raw) == "table" and tonumber(raw.payDay) then
        b.payDay = math.max(b.payDay, tonumber(raw.payDay))
      end
    end)
  end
  events:on("battle.ended", function(ev)
    local b = self.battle
    local info = self.adapter and self.adapter.battleInfo and self.adapter:battleInfo(ev) or {}
    if not b and info.key ~= nil and self.lastBattle and self.lastBattle.key == info.key then
      -- Gen 2's second report of a finished battle. A catch only shows
      -- up here, so let it update the result.
      if ev and ev.result == "caught" then self.lastBattle.result = "caught" end
      return
    end
    if b and b.bagAtStart and self.adapter then
      -- Any bag item that went down during the fight was used, balls
      -- included. Rules that allow balls can check b.itemsUsedList.
      local now = self.adapter:bagSnapshot()
      b.itemsUsedList = {}
      for id, before in pairs(b.bagAtStart) do
        local a, c = tonumber(before) or 0, tonumber(now[id]) or 0
        if c < a then b.itemsUsedList[#b.itemsUsedList + 1] = id end
      end
      b.itemsUsed = #b.itemsUsedList > 0
    end
    if b then b.result = ev and ev.result end
    self:dispatch("battle.ended", ev)
    -- kept for rules that react to the story flag a win sets afterwards
    -- (gym leaders' EVENT_BEAT_* flags are set in the battle's onFinish)
    self.lastBattle = b
    self.battle = nil
  end)

  -- Where the player is, for trackers asking "inside the gym?".
  -- Registered before the dispatcher below so trackers see the new map id.
  events:on("map.entered", function(ev)
    if ev and ev.mapId then self.map = ev.mapId end
  end)

  -- Every other event a core rule or tracker asked for.
  local wired = { ["battle.started"] = true, ["battle.ended"] = true }
  local names = {}
  for name in pairs(self.eventRules) do names[name] = true end
  for name in pairs(self.trackerEvents) do names[name] = true end
  -- these come from core.update below, not engine events
  names.tick, names.frame = nil, nil
  -- sent by this mod's own menus (rules/common.lua)
  for name in pairs(names) do if name:match("^ui%.") then names[name] = nil end end
  for name in pairs(names) do
    if not wired[name] then
      wired[name] = true
      local supported = mod:supports("events", name)
      if supported then
        events:on(name, function(ev) self:dispatch(name, ev) end)
      else
        self:log("event %s not supported here; its rules stay locked", name)
      end
    end
  end

  -- core.update wraps the whole game step. State rules run here at most
  -- once a frame, and only when something marked them dirty.
  -- "frame" and "tick" are made-up events for trackers that watch things
  -- the engine has no event for (Pikachu's idle dance, a wall bump).
  -- "frame" runs every frame and "tick" four times a second, each only if
  -- a tracker asked for it.
  local TICK = 0.25
  local tickClock = 0
  mod.hooks:wrap("core.update", function(nextFn, game, dt)
    local result = nextFn(game, dt)
    if self.active then
      self.recheckClock = (self.recheckClock or 0) + (tonumber(dt) or 0)
      if self.recheckClock >= RECHECK_SECONDS then
        self.recheckClock = 0
        self.dirty = true
      end
    end
    if self.trackerEvents.frame and self.active then
      local ok, err = pcall(self.dispatch, self, "frame", { dt = dt })
      if not ok then mod.log:warn("frame failed: %s", tostring(err)) end
    end
    if self.trackerEvents.tick and self.active then
      tickClock = tickClock + (tonumber(dt) or 0)
      if tickClock >= TICK then
        local elapsed = tickClock
        tickClock = 0
        local ok, err = pcall(self.dispatch, self, "tick", { dt = elapsed })
        if not ok then mod.log:warn("tick failed: %s", tostring(err)) end
      end
    end
    if self.dirty and self.active then
      local ok, err = pcall(self.evaluateState, self, "event", false)
      if not ok then
        self.dirty = false
        mod.log:warn("state evaluation failed: %s", tostring(err))
      end
    end
    return result
  end)
end

-- ------------------ rows for the menu and the API
-- Builds plain rows that never share live tables.
function Engine:status(key)
  local def = self.registry:get(key)
  local record = self.ledger:record(key)
  if not def and not record then return nil end
  local row = {
    key = key,
    unlocked = record ~= nil,
    at = record and record.at,
    how = record and record.how,
    loose = record and record.loose or nil,
    progress = record == nil and self.ledger:progress(key) or nil,
    pinned = record == nil and self.ledger:isPinned(key) or nil,
  }
  if def then
    local shown = self:display(def)
    row.id, row.title, row.description = def.id, shown.title, shown.description
    row.points, row.goal, row.unit = shown.points, def.goal, def.unit
    row.official, row.raId, row.raGameId = shown.official, shown.raId, shown.raGameId
    row.author, row.raType, row.badge = shown.author, shown.raType, shown.badge
    row.extra, row.fidelity, row.note = def.extra, def.fidelity, def.note
    row.hidden, row.category = def.hidden, def.category
    row.source, row.provider = def.source, def.provider
    row.available = self.game ~= nil and self.registry.appliesTo(def, self.game)
      and not (def.extra and not self:extrasOn())
    row.archived = false
    if self:offItsCart(def) then row.available, row.offCart = false, true end
    local list = self.game and self:activeList()
    if list then
      local by = def.source == "core" and self.registry.borrows[def.key]
      if self:tracksRa(def) or (by and by[list.provider]) then
        -- the RA list steps aside for the cart's own, and so does a check
        -- the list borrows
        row.available, row.replaced = false, true
      elseif def.source ~= "core" and def.provider == list.provider then
        row.official, row.listed = true, true
        row.raType, row.listTitle, row.listLabel = def.type, list.title, list.label
      end
    end
  else
    -- Saved, but nothing defines it this session: its provider is missing.
    row.title = record.title or key
    row.description = ""
    row.source = record.source
    row.provider = key:match("^mod:([^:]+):")
    row.available = false
    row.archived = true
    row.points = 0
  end
  return row
end

-- Every row for the running game: definitions that apply, plus archived
-- records from the save.
function Engine:rows()
  local rows, seen = {}, {}
  for _, key in ipairs(self.registry.order) do
    local def = self.registry.defs[key]
    if self.game == nil or self.registry.appliesTo(def, self.game) then
      local row = self:status(key)
      -- switched-off extras disappear unless already earned
      if row.available or row.unlocked or self.game == nil then
        rows[#rows + 1] = row
      end
      seen[key] = true
    end
  end
  local data = self.ledger:peek()
  for _, key in ipairs(self.util.sortedKeys(data and data.unlocked)) do
    if not seen[key] then rows[#rows + 1] = self:status(key) end
  end
  return rows
end

-- ------------------ pins
-- Achievements the player is following: first in the menu, and in the
-- tracker (ui/toast.lua) and on the second screen. Kept in the ledger, so
-- they ride in the save. Unlocking one unpins it (Ledger:unlock).

-- Rows for the pinned keys that still apply here and aren't earned yet.
function Engine:pinnedRows()
  local out = {}
  if not self.game then return out end
  for _, key in ipairs(self.ledger:pins()) do
    local row = self:status(key)
    if row and row.available and not row.unlocked and not row.archived then out[#out + 1] = row end
  end
  return out
end

-- Pin or unpin key. Returns true (pinned), false (unpinned), or nil and a
-- reason: "no_save", "unknown", "unlocked" or "full".
function Engine:togglePin(key)
  if not self.game then return nil, "no_save" end
  local row = self:status(key)
  if not row or row.reference then return nil, "unknown" end
  if self.ledger:isPinned(key) then return self.ledger:setPinned(self.game, key, false) end
  if row.unlocked then return nil, "unlocked" end
  if not row.available or row.archived then return nil, "unknown" end
  return self.ledger:setPinned(self.game, key, true)
end

-- Totals only count achievements you can earn here, never catalog entries
-- or archived ones.
function Engine:totals(filterSource)
  local t = { earned = 0, total = 0, points = 0, maxPoints = 0, archived = 0 }
  for _, row in ipairs(self:rows()) do
    if row.archived then
      t.archived = t.archived + 1
    elseif row.available and (not filterSource or row.source == filterSource) then
      t.total = t.total + 1
      t.maxPoints = t.maxPoints + (row.points or 0)
      if row.unlocked then
        t.earned = t.earned + 1
        t.points = t.points + (row.points or 0)
      end
    end
  end
  return t
end

-- In-game play time in seconds, or nil if the adapter can't tell.
function Engine:playTime()
  local a = self.adapter
  if not (a and a.playTime) then return nil end
  local ok, t = pcall(a.playTime, a)
  return ok and t or nil
end

-- Official RetroAchievements entries only, no bonus ones or other mods:
-- the numbers the leaderboard compares. On a cart with its own list, that
-- list's entries instead. `reachedAt` is the play time in seconds of the
-- latest official unlock, or nil if there are none.
function Engine:officialTotals()
  local t = { earned = 0, total = 0, points = 0, maxPoints = 0 }
  local list = self:activeList()
  for _, row in ipairs(self:rows()) do
    local counts
    if list then counts = row.listed == true
    else counts = row.source == "core" and row.official end
    if counts and row.available then
      t.total = t.total + 1
      t.maxPoints = t.maxPoints + (row.points or 0)
      if row.unlocked then
        t.earned = t.earned + 1
        t.points = t.points + (row.points or 0)
        -- the score was reached at the latest unlock's play time; records
        -- from before 1.2.0 have none, so use the time now
        local record = self.ledger:record(row.key)
        local pt = record and tonumber(record.pt) or self:playTime()
        if pt and (t.reachedAt == nil or pt > t.reachedAt) then t.reachedAt = pt end
      end
    end
  end
  return t
end

return Engine

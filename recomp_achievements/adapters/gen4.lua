-- adapters/gen4.lua
-- Turns HeartGold and SoulSilver state into plain "facts" for the rules, like
-- the other adapters. It reads the live adventure and never writes to it.
-- Engine 0.4.35 (src/core/game4/Profile.lua). mod.game.player is the save:
--   player.version          "heartgold" | "soulsilver"
--   player.flags["n"]       pret flag numbers as text (FLAG_GAME_CLEAR = "2404");
--                           trainer n's flag is TRAINER_FLAG_BASE + n
--   player.vars["n"]        pret var numbers (VAR_* >= 0x4000)
--   player.badgeSet["n"]    Johto 0-7 (Zephyr first), Kanto 8-15 (Boulder first)
--   player.caught / seen    by National Dex number, as text
--   player.party, box       Pokémon with species (National Dex), level, isEgg
--   player.inventory["n"]   item number -> count; the PC is player.pc
--   player.records["n"]     game stats (pret GAME_STAT_*)
--   player.hallOfFame       { total, teams }
--   player.trainers["n"]    trainers beaten, by trainer number (the engine keeps
--                           these here, not in the trainer flags)
--   player.taken["m:o"]     item balls picked up, by map and object number
-- Flags are written straight into player.flags, so there is no cache to follow.
-- Names come from data/gen4_hgss.lua, generated from pret by tools/gen4_data.py.
-- ------------------

local Gen4 = {}
Gen4.__index = Gen4

Gen4.VERSIONS = { heartgold = true, soulsilver = true }
Gen4.JOHTO = { "ZEPHYR", "HIVE", "PLAIN", "FOG", "STORM", "MINERAL", "GLACIER", "RISING" }
Gen4.KANTO = { "BOULDER", "CASCADE", "THUNDER", "RAINBOW", "SOUL", "MARSH", "VOLCANO", "EARTH" }

local EMPTY = { flags = {}, trainerIds = {}, vars = {}, species = {}, itemIds = {}, moves = {},
                speciesNames = {}, trainerFlagBase = 1360 }

function Gen4.new(mod, util, loadData)
  return setmetatable({ mod = mod, util = util, loadData = loadData }, Gen4)
end

function Gen4:game() return self.mod.game end

-- The live adventure. save.loaded carries it too (eventSave), for the moment
-- before mod.game points at it.
function Gen4:save()
  local game = self.mod.game
  local p = type(game) == "table" and rawget(game, "player") or nil
  if type(p) == "table" and Gen4.VERSIONS[p.version] then return p end
  local ev = self.eventSave
  if type(ev) == "table" and Gen4.VERSIONS[ev.version] then return ev end
  return p
end

function Gen4:version()
  local p = self:save()
  return type(p) == "table" and Gen4.VERSIONS[p.version] and p.version or nil
end

function Gen4:data()
  if self.cached == nil then
    local ok, d = pcall(self.loadData or function() return nil end)
    self.cached = ok and type(d) == "table" and d or false
    if self.cached then
      local names = {}
      for name, n in pairs(self.cached.species or {}) do names[n] = name end
      self.cached.speciesNames = names
    end
  end
  return self.cached or EMPTY
end

function Gen4:playTime()
  local p = self:save()
  return p and math.floor(tonumber(p.playtime) or 0) or nil
end

-- t[n] or t["n"], the save uses text keys
local function at(t, n)
  if type(t) ~= "table" or n == nil then return nil end
  local v = t[tostring(n)]
  if v == nil then v = t[tonumber(n)] end
  return v
end
Gen4.at = at

local function count(t)
  local n = 0
  for _, v in pairs(type(t) == "table" and t or {}) do if v then n = n + 1 end end
  return n
end

function Gen4:speciesName(x)
  if type(x) == "number" then return self:data().speciesNames[x] or x end
  if type(x) == "string" then return x:upper() end
  return x
end

function Gen4:speciesId(x)
  if type(x) == "number" then return x end
  return self:data().species[tostring(x):upper()]
end

-- A flag by number or pret name. TRAINER_* names (and their flag numbers)
-- read player.trainers, where the engine marks a trainer beaten.
function Gen4:flag(id)
  if type(id) == "string" then id = self:data().flags[id] end
  if type(id) ~= "number" then return nil end
  local p = self:save()
  local base = self:data().trainerFlagBase or 1360
  if id > base and id <= base + 1023 and self:data().trainerIds[id - base] then
    if at(p and p.trainers, id - base) then return true end
  end
  local v = at(p and p.flags, id)
  return v == true or v == 1
end

-- ------------------ area sweeps
-- The people and items on a map, read once from the engine's own map data
-- (the same lists mod.world:mapOverview reads, src/world/game4/WorldAPI.lua),
-- then checked against the adventure. Maps are read a few at a time, so a
-- sweep shows nothing until its maps are all in.
Gen4.MAPS_PER_PASS = 8

function Gen4:mapNumber(name)
  local d = self:data()
  if not d.mapNumbers then
    d.mapNumbers = {}
    for n, nm in pairs(d.maps or {}) do d.mapNumbers[nm] = n end
  end
  return d.mapNumbers[name]
end

function Gen4:mapContents(name)
  self.index = self.index or {}
  local got = self.index[name]
  if got ~= nil then return got or nil end
  if (self.readThisPass or 0) >= Gen4.MAPS_PER_PASS then return nil end
  self.readThisPass = (self.readThisPass or 0) + 1
  local game, map = self.mod.game, self:mapNumber(name)
  local world = type(game) == "table" and rawget(game, "world") or nil
  local events = type(game) == "table" and rawget(game, "events") or nil
  if not (map and world and world.allObjects) then return nil end
  local ok, out = pcall(function()
    -- People and item balls that are hidden right now (a trainer who only
    -- turns up later, a ball behind an event) count once they're beaten or
    -- taken, like mapOverview shows them.
    local c = { trainers = {}, items = {}, hidden = {}, shown = {} }
    for _, o in ipairs(world.objects and world:objects(map) or {}) do c.shown[o] = true end
    for _, o in ipairs(world:allObjects(map) or {}) do
      local shown = c.shown[o] == true or not world.objects
      if o.trainer and o.trainer ~= 0 then c.trainers[#c.trainers + 1] = { o.trainer, shown } end
      if o.item and o.item ~= 0 then c.items[#c.items + 1] = { map .. ":" .. tostring(o.id), o.flag or 0, shown } end
    end
    c.shown = nil
    local data = events and events.mapData and events:mapData(map)
    for _, spot in ipairs(data and data.background or {}) do
      if spot.kind == 2 then c.hidden[#c.hidden + 1] = spot.id - 7200 end
    end
    return c
  end)
  self.index[name] = ok and out or false
  return ok and out or nil
end

function Gen4:var(id)
  if type(id) == "string" then id = self:data().vars[id] end
  local p = self:save()
  return tonumber(at(p and p.vars, id)) or 0
end

-- Every stored Pokémon, party and Boxes. Eggs only with withEggs.
function Gen4:eachMon(fn, withEggs)
  local p = self:save()
  if type(p) ~= "table" then return end
  for _, list in ipairs({ p.party, p.box }) do
    for _, mon in pairs(type(list) == "table" and list or {}) do
      if type(mon) == "table" and mon.species and (withEggs or not mon.isEgg) then fn(mon) end
    end
  end
end

function Gen4:partySnapshot()
  local p = self:save()
  local out = {}
  for i, mon in ipairs(p and p.party or {}) do
    if type(mon) == "table" then
      out[i] = { species = self:speciesName(tonumber(mon.species)), level = tonumber(mon.level) or 0, isEgg = mon.isEgg }
    end
  end
  return out
end

function Gen4:bagSnapshot()
  local p = self:save()
  local out = {}
  for k, n in pairs(type(p) == "table" and type(p.inventory) == "table" and p.inventory or {}) do
    if tonumber(k) then out[tonumber(k)] = tonumber(n) or 0 end
  end
  return out
end

-- battle.started gives the trainer as a number, rules use pret names.
function Gen4:battleInfo(ev)
  local id = type(ev) == "table" and tonumber(ev.trainerId) or nil
  return { trainerName = id and self:data().trainerIds[id] or nil }
end

function Gen4:battleStyle()
  local p = self:save() or {}
  local s = type(p.settings) == "table" and p.settings or {}
  -- settings[3] is the battle style, 1 for SET (src/core/game4/Options.lua)
  return tonumber(s[3]) == 1 and "set" or "shift"
end

function Gen4:facts()
  local p = self:save() or {}
  local self_ = self
  local f = {}
  f.version = p.version
  f.generation = 4
  f.flag = function(id) return self_:flag(id) == true end
  f.var = function(id) return self_:var(id) end
  f.allFlags = function(list) for _, id in ipairs(list) do if not f.flag(id) then return false end end return true end
  f.countFlags = function(list) local n = 0 for _, id in ipairs(list) do if f.flag(id) then n = n + 1 end end return n end
  f.anyFlag = function(list) for _, id in ipairs(list) do if f.flag(id) then return true end end return false end
  f.badge = function(n) return at(p.badgeSet, n) == true end
  f.hasBadge = function(name)
    for i, b in ipairs(Gen4.JOHTO) do if b == name then return f.badge(i - 1) end end
    for i, b in ipairs(Gen4.KANTO) do if b == name then return f.badge(i + 7) end end
    return false
  end
  f.badgeCount = function() return count(p.badgeSet) end
  f.money = function() return tonumber(p.money) or 0 end
  f.coins = function() return tonumber(p.coins) or 0 end
  f.speciesName = function(x) return self_:speciesName(x) end
  f.dexOwned = function() return count(p.caught) end
  f.dexSeen = function() return count(p.seen) end
  f.owns = function(species)
    local n = self_:speciesId(species)
    return n ~= nil and at(p.caught, n) == true
  end
  f.party = function()
    local out = {}
    for _, m in ipairs(type(p.party) == "table" and p.party or {}) do
      if type(m) == "table" then
        out[#out + 1] = { species = self_:speciesName(tonumber(m.species)), level = tonumber(m.level) or 0,
                          isEgg = m.isEgg, raw = m }
      end
    end
    return out
  end
  f.partySize = function() return #f.party() end
  f.has = function(species)
    local want = self_:speciesId(species)
    local found = false
    self_:eachMon(function(m) if tonumber(m.species) == want then found = true end end)
    return found
  end
  f.anyMon = function(test)
    local found = false
    self_:eachMon(function(m)
      if not found and test(self_:speciesName(tonumber(m.species)), m) then found = true end
    end)
    return found
  end
  f.itemCount = function(name)
    local id = type(name) == "number" and name or self_:data().itemIds[tostring(name):upper()]
    if not id then return 0 end
    return (tonumber(at(p.inventory, id)) or 0) + (tonumber(at(p.pc, id)) or 0)
  end
  f.hasItem = function(name) return f.itemCount(name) > 0 end
  f.record = function(n) return tonumber(at(p.records, n)) or 0 end
  f.gameStat = f.record
  f.battleStyle = function() return self_:battleStyle() end
  f.gameCleared = function() return f.flag("FLAG_GAME_CLEAR") end
  f.hallOfFame = function()
    local h = type(p.hallOfFame) == "table" and p.hallOfFame or {}
    return tonumber(h.total) or 0, type(h.teams) == "table" and h.teams or {}
  end
  f.trainerBeaten = function(name) return f.flag(name) end
  -- Done and total for the maps' trainers and items, or nil while maps are
  -- still being read. opts.kinds picks "trainers", "items", "hidden";
  -- opts.skipTrainer(name) leaves a trainer out.
  self.readThisPass = 0
  f.area = function(maps, opts)
    opts = opts or {}
    local kinds = opts.kinds or { trainers = true, items = true, hidden = true }
    local names = self_:data().trainerIds
    local done, total, ready = 0, 0, true
    local counted = {}
    for _, name in ipairs(maps) do
      local c = self_:mapContents(name)
      if not c then ready = false
      else
        if kinds.trainers and not name:match("_GYM") then
          for _, row in ipairs(c.trainers) do
            local t, beaten = row[1], at(p.trainers, row[1]) and true or false
            local tn = names[t]
            if not counted[t] and (row[2] or beaten) and not (opts.skipTrainer and opts.skipTrainer(tn or "")) then
              counted[t] = true
              total = total + 1
              if beaten then done = done + 1 end
            end
          end
        end
        if kinds.items then
          for _, it in ipairs(c.items) do
            local taken = (type(p.taken) == "table" and p.taken[it[1]]) or (it[2] ~= 0 and at(p.flags, it[2]))
            if it[3] or taken then
              total = total + 1
              if taken then done = done + 1 end
            end
          end
        end
        if kinds.hidden then
          for _, fl in ipairs(c.hidden) do
            total = total + 1
            if at(p.flags, fl) then done = done + 1 end
          end
        end
      end
    end
    if not ready then return nil end
    return done, total
  end
  -- Whether a Pokémon in battle is the player's: the battle's position for it
  -- is side 1 (src/mods/gen4/Records.lua place).
  f.playerSide = function(mon, battle)
    local game = self_.mod.game
    local b = battle or (type(game) == "table" and rawget(game, "battle")) or nil
    if type(b) ~= "table" or type(b.position) ~= "function" or type(mon) ~= "table" then return nil end
    local ok, side = pcall(b.position, b, mon)
    if not ok or side == nil then return nil end
    return side == 1
  end
  -- A species' types ("ROCK", "FLYING"), from the cartridge through mod.content.
  f.types = function(species)
    local name = type(species) == "number" and self_:speciesName(species) or species
    local reg = self_.mod.content and self_.mod.content.pokemon
    if type(name) ~= "string" or not reg or not reg.get then return {} end
    local ok, rec = pcall(reg.get, reg, name)
    return ok and type(rec) == "table" and type(rec.types) == "table" and rec.types or {}
  end
  -- The trainers on a set of maps, or nil while maps are still being read.
  f.trainersOn = function(maps)
    local out = {}
    for _, name in ipairs(maps) do
      local c = self_:mapContents(name)
      if not c then return nil end
      for _, row in ipairs(c.trainers) do out[#out + 1] = self_:data().trainerIds[row[1]] or row[1] end
    end
    return out
  end
  -- Every map whose name is one of `prefixes` or starts with it and "_".
  f.mapsLike = function(prefixes)
    local out = {}
    for _, nm in pairs(self_:data().maps or {}) do
      for _, pre in ipairs(prefixes) do
        if nm == pre or nm:sub(1, #pre + 1) == pre .. "_" then out[#out + 1] = nm break end
      end
    end
    table.sort(out)
    return out
  end
  f.player = function() return p end
  f.data = function() return self_:data() end
  return f
end

return Gen4

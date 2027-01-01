-- adapters/gen5.lua
-- Turns Black and White state into plain "facts" for the rules, like the
-- other adapters. It reads the live adventure and never writes to it.
-- Engine 0.4.35 (src/core/game5/Profile.lua). mod.game.player is the save:
--   player.version            "black" | "white"
--   player.flags[n]           the cartridge's flag numbers, 0 to 4095
--   player.vars[n]            var numbers (0x4000 and up)
--   player.badges[1..8]       Trio first, Legend last
--   player.caught / seen      by National Dex number
--   player.party              Pokémon with id (National Dex), level, form
--   player.boxes[b][slot]     the same
--   player.inventory[n]       item number -> count
--   player.defeatedTrainers[n] trainer numbers beaten
--   player.playtime           seconds
-- Black and White have no decompiled names, so rules name species and
-- trainers by number.
-- ------------------

local Gen5 = {}
Gen5.__index = Gen5

Gen5.VERSIONS = { black = true, white = true }
Gen5.UNOVA = { "TRIO", "BASIC", "INSECT", "BOLT", "QUAKE", "JET", "FREEZE", "LEGEND" }

function Gen5.new(mod, util, loadData)
  return setmetatable({ mod = mod, util = util, loadData = loadData }, Gen5)
end

function Gen5:game() return self.mod.game end

function Gen5:save()
  local game = self.mod.game
  local p = type(game) == "table" and rawget(game, "player") or nil
  if type(p) == "table" and Gen5.VERSIONS[p.version] then return p end
  local ev = self.eventSave
  if type(ev) == "table" and Gen5.VERSIONS[ev.version] then return ev end
  return p
end

function Gen5:version()
  local p = self:save()
  return type(p) == "table" and Gen5.VERSIONS[p.version] and p.version or nil
end

-- data/gen5_bw.lua: map trainers and item flags by place name
function Gen5:data()
  if self.cached == nil then
    local ok, d = pcall(self.loadData or function() return nil end)
    self.cached = ok and type(d) == "table" and d or false
  end
  return self.cached or { places = {} }
end

-- Text the cartridge keeps: bank 190 is trainer names, 89 place names
-- (src/world/game5/WorldAPI.lua placeName).
function Gen5:text(bank, n)
  local game = self.mod.game
  local text = type(game) == "table" and rawget(game, "text") or nil
  if not (text and text.get and n) then return nil end
  local ok, s = pcall(text.get, text, bank, n)
  return ok and type(s) == "string" and s or nil
end

-- The place name of a map ("ZONE_391" or the engine's own map key).
function Gen5:placeOf(map)
  local game = self.mod.game
  local field = type(game) == "table" and rawget(game, "field") or nil
  if not (field and field.zone) then return nil end
  local ok, zone = pcall(function()
    local key = map
    local n = type(map) == "string" and tonumber(map:match("^ZONE_(%d+)$"))
    if n and field.mapName then key = field:mapName(n) end
    return field:zone(key or game.player.map)
  end)
  return ok and type(zone) == "table" and self:text(89, zone.place) or nil
end

function Gen5:playTime()
  local p = self:save()
  return p and math.floor(tonumber(p.playtime) or 0) or nil
end

local function at(t, n)
  if type(t) ~= "table" or n == nil then return nil end
  local v = t[tonumber(n) or n]
  if v == nil then v = t[tostring(n)] end
  return v
end
Gen5.at = at

local function count(t)
  local n = 0
  for _, v in pairs(type(t) == "table" and t or {}) do if v then n = n + 1 end end
  return n
end

local function species(mon) return tonumber(mon.id or mon.species) end

function Gen5:speciesName(x) return x end
function Gen5:speciesId(x) return tonumber(x) end

function Gen5:flag(id)
  local p = self:save()
  local v = at(p and p.flags, id)
  return v == true or v == 1
end

function Gen5:var(id)
  local p = self:save()
  return tonumber(at(p and p.vars, id)) or 0
end

function Gen5:eachMon(fn, withEggs)
  local p = self:save()
  if type(p) ~= "table" then return end
  local function visit(list)
    for _, mon in pairs(type(list) == "table" and list or {}) do
      if type(mon) == "table" and species(mon) and (withEggs or not mon.isEgg) then fn(mon) end
    end
  end
  visit(p.party)
  for _, box in pairs(type(p.boxes) == "table" and p.boxes or {}) do visit(box) end
end

function Gen5:partySnapshot()
  local p = self:save()
  local out = {}
  for i, mon in ipairs(p and p.party or {}) do
    if type(mon) == "table" then
      out[i] = { species = species(mon), level = tonumber(mon.level) or 0, isEgg = mon.isEgg }
    end
  end
  return out
end

function Gen5:bagSnapshot()
  local p = self:save()
  local out = {}
  for k, n in pairs(type(p) == "table" and type(p.inventory) == "table" and p.inventory or {}) do
    if tonumber(k) then out[tonumber(k)] = tonumber(n) or 0 end
  end
  return out
end

-- Black and White trainers go by number, with the cartridge's name beside it.
function Gen5:battleInfo(ev)
  local id = type(ev) == "table" and tonumber(ev.trainerId) or nil
  return { trainerId = id, extra = id and { trainerName = self:text(190, id) } or nil }
end

function Gen5:battleStyle()
  local p = self:save() or {}
  return p.setStyle == true and "set" or "shift"
end

function Gen5:facts()
  local p = self:save() or {}
  local self_ = self
  local f = {}
  f.version = p.version
  f.generation = 5
  f.flag = function(id) return self_:flag(id) == true end
  f.var = function(id) return self_:var(id) end
  f.allFlags = function(list) for _, id in ipairs(list) do if not f.flag(id) then return false end end return true end
  f.countFlags = function(list) local n = 0 for _, id in ipairs(list) do if f.flag(id) then n = n + 1 end end return n end
  f.anyFlag = function(list) for _, id in ipairs(list) do if f.flag(id) then return true end end return false end
  f.badge = function(n) return at(p.badges, n) == true end
  f.hasBadge = function(name)
    for i, b in ipairs(Gen5.UNOVA) do if b == name then return f.badge(i) end end
    return false
  end
  f.badgeCount = function() return count(p.badges) end
  f.money = function() return tonumber(p.money) or 0 end
  f.speciesName = function(x) return x end
  f.dexOwned = function() return count(p.caught) end
  f.dexSeen = function() return count(p.seen) end
  f.owns = function(n) return at(p.caught, tonumber(n)) == true end
  f.party = function()
    local out = {}
    for _, m in ipairs(type(p.party) == "table" and p.party or {}) do
      if type(m) == "table" then
        out[#out + 1] = { species = species(m), level = tonumber(m.level) or 0, isEgg = m.isEgg, raw = m }
      end
    end
    return out
  end
  f.partySize = function() return #f.party() end
  f.has = function(n)
    local want, found = tonumber(n), false
    self_:eachMon(function(m) if species(m) == want then found = true end end)
    return found
  end
  f.anyMon = function(test)
    local found = false
    self_:eachMon(function(m) if not found and test(species(m), m) then found = true end end)
    return found
  end
  f.itemCount = function(id) return tonumber(at(p.inventory, tonumber(id))) or 0 end
  f.hasItem = function(id) return f.itemCount(id) > 0 end
  f.battleStyle = function() return self_:battleStyle() end
  f.trainerBeaten = function(id) return at(p.defeatedTrainers, tonumber(id)) == true end
  f.gameCleared = function() return p.postgame == true end
  f.placeOf = function(map) return self_:placeOf(map) end
  -- Done and total over places' trainers and items (data/gen5_bw.lua).
  -- kinds picks trainers, items, hidden; skip lists trainer numbers left out.
  f.places = function(names, kinds, skip)
    kinds = kinds or { trainers = true, items = true, hidden = true }
    local no = {}
    for _, n in ipairs(skip or {}) do no[n] = true end
    local places = self_:data().places or {}
    local done, total, seen = 0, 0, {}
    for _, name in ipairs(names) do
      local pl = places[name] or {}
      if kinds.trainers then
        for _, t in ipairs(pl.trainers or {}) do
          if not no[t] and not seen["t" .. t] then
            seen["t" .. t] = true
            total = total + 1
            if at(p.defeatedTrainers, t) then done = done + 1 end
          end
        end
      end
      for _, kind in ipairs({ "items", "hidden" }) do
        if kinds[kind] then
          for _, fl in ipairs(pl[kind] or {}) do
            if not seen["f" .. fl] then
              seen["f" .. fl] = true
              total = total + 1
              if at(p.flags, fl) then done = done + 1 end
            end
          end
        end
      end
    end
    return done, total
  end
  f.player = function() return p end
  f.data = function() return {} end
  return f
end

return Gen5

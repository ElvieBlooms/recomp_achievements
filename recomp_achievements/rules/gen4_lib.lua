-- rules/gen4_lib.lua
-- HeartGold and SoulSilver building blocks, added to rules/gen3_lib.lua's
-- (main.lua passes that table in). Facts come from adapters/gen4.lua, and
-- flags, trainers, species and items use pret names ("FLAG_CAUGHT_LUGIA",
-- "TRAINER_PKMN_TRAINER_RED_RED", "LUGIA", "RED_FLUTE").
--   ra = { heartgold = <RA id>, soulsilver = <RA id> }
-- ------------------

return function(L)
  local with = L.with

  -- Badges by the game's own number: Johto 0-7 (Zephyr first), Kanto 8-15.
  function L.badge4(id, ra, title, n, extra)
    return L.state(id, ra, title, function(f) return f.badge(n) end, with({ category = "GYMS" }, extra))
  end

  -- A catch as it happens. opts.noMasterBall refuses a Master Ball. The save
  -- can't tell which ball was used, so without that option a Pokémon already
  -- in the Pokédex counts too.
  function L.caught(id, ra, title, species, opts, extra)
    opts = opts or {}
    local want = {}
    for _, s in ipairs(type(species) == "table" and species or { species }) do want[s] = true end
    local rule = L.onEvent(id, ra, title, "pokemon.caught", function(ev)
      local s = type(ev) == "table" and tostring(ev.species or ""):upper() or ""
      if not want[s] then return false end
      if opts.noMasterBall and tostring(ev.ball or ""):upper() == "MASTER_BALL" then return false end
      return true
    end, with({ category = "POKEMON" }, extra))
    if not opts.noMasterBall then
      rule.check = function(f)
        for s in pairs(want) do if f.owns(s) then return true end end
        return false
      end
    end
    return rule
  end

  -- Every one of a list caught, at any time (the Pokédex keeps them).
  function L.ownsAll(id, ra, title, list, extra)
    return L.state(id, ra, title, function(f)
      local n = 0
      for _, s in ipairs(list) do if f.owns(s) then n = n + 1 end end
      if n >= #list then return true end
      return n
    end, with({ category = "POKEMON", goal = #list, unit = "POKEMON" }, extra))
  end

  -- Caught in the Johto Pokédex, counted from data/gen4_hgss.lua's johto list.
  function L.johtoAtLeast(id, ra, title, n, extra)
    return L.state(id, ra, title, function(f)
      local list = f.data().johto or {}
      local c = 0
      for _, s in ipairs(list) do if f.owns(s) then c = c + 1 end end
      if c >= n then return true end
      return c
    end, with({ category = "POKEDEX", goal = n, unit = "POKEMON" }, extra))
  end

  -- Every item of a list held at once (bag counts).
  function L.allItems(id, ra, title, items, extra)
    return L.state(id, ra, title, function(f)
      local n = 0
      for _, it in ipairs(items) do if f.hasItem(it) then n = n + 1 end end
      if n >= #items then return true end
      return n
    end, with({ category = "ITEMS", goal = #items, unit = "ITEMS" }, extra))
  end

  -- Never part of a sweep: the rival and the partner in multi battles.
  local NOT_SWEPT = { "TRAINER_RIVAL_", "TRAINER_PARTNER_" }
  local function skipTrainer(name)
    for _, pre in ipairs(NOT_SWEPT) do if name:sub(1, #pre) == pre then return true end end
    return false
  end
  L.skipTrainer4 = skipTrainer

  -- Every trainer and/or item on a set of maps. prefixes are map names, each
  -- also matching the maps named after it ("VIOLET" takes VIOLET_POKEMART);
  -- gyms' trainers are left out. kinds: { trainers = true, items = true,
  -- hidden = true } by default. Progress is a percentage.
  function L.area4(id, ra, title, prefixes, kinds, extra)
    local maps
    return L.state(id, ra, title, function(f)
      maps = maps or f.mapsLike(prefixes)
      local done, total = f.area(maps, { kinds = kinds, skipTrainer = skipTrainer })
      if not done or total == 0 then return false end
      if done >= total then return true end
      return math.floor(done * 100 / total)
    end, with({ category = "COMPLETION", goal = 100, unit = "PCT", fidelity = "interpretation" }, extra))
  end

  -- ------------------ challenges
  local function setStyle(f) return f.battleStyle() == "set" end
  local function capOk(f, cap) return L.partyMax(f) <= cap end
  local function banned(f, types)
    if not types then return false end
    local no = {}
    for _, t in ipairs(types) do no[t] = true end
    for _, m in ipairs(f.party()) do
      if not m.isEgg then
        for _, t in ipairs(f.types(m.raw and tonumber(m.raw.species) or m.species)) do
          if no[tostring(t):upper()] then return true end
        end
      end
    end
    return false
  end
  L.bannedTypes = banned

  -- HeartGold's gym challenges: beat `leader` in SET style with nothing above
  -- `cap`, and no super effective hit from the player's side in that battle.
  function L.cleanWin(id, ra, title, leader, cap, extra)
    return L.tracker(id, ra, title, {
      ["battle.started"] = function(s, ev, f, ctx)
        local b = ctx.battle
        s.on = b and b.trainerId == leader or false
        s.broken = s.on and not (setStyle(f) and capOk(f, cap)) or false
      end,
      ["battle.damage_dealt"] = function(s, ev, f)
        if not s.on or type(ev) ~= "table" then return end
        if (tonumber(ev.typeMult) or 10) > 10 and f.playerSide(ev.user, ev.battle) == true then s.broken = true end
      end,
      ["battle.ended"] = function(s, ev, f, ctx)
        local b = ctx.battle
        if not (s.on and b and b.trainerId == leader) then return end
        s.on = false
        if s.broken or not (ev and ev.result == "win") or not capOk(f, cap) then return end
        return true
      end,
    }, function(s) s.on, s.broken = false, false end, with({ category = "CHALLENGE",
      note = ("SET battle style, nothing above level %d, and no super effective hits."):format(cap) }, extra))
  end

  -- SoulSilver's gym challenges: walk into the gym with nothing above `cap`
  -- and beat every trainer there (or only those in opts.only) in SET style
  -- without leaving. opts.noTypes bans Pokémon of those types, opts.noItems
  -- bag items in the fights.
  function L.gymRun(id, ra, title, maps, cap, opts, extra)
    opts = opts or {}
    local inGym = {}
    for _, m in ipairs(maps) do inGym[m] = true end
    local function fine(f) return setStyle(f) and capOk(f, cap) and not banned(f, opts.noTypes) end
    return L.tracker(id, ra, title, {
      ["map.entered"] = function(s, ev, f)
        local here = type(ev) == "table" and ev.mapId
        local from = type(ev) == "table" and ev.fromMapId
        if inGym[here] and not inGym[from] then
          s.beaten, s.broken = {}, not capOk(f, cap)
        elseif not inGym[here] then
          s.beaten, s.broken = {}, true
        end
      end,
      ["battle.started"] = function(s, ev, f)
        if s.beaten and not fine(f) then s.broken = true end
      end,
      ["battle.ended"] = function(s, ev, f, ctx)
        local b = ctx.battle
        if not (s.beaten and b and b.trainerId) or s.broken then return end
        if not (ev and ev.result == "win") or not fine(f) then s.broken = true return end
        if opts.noItems and b.itemsUsed then s.broken = true return end
        s.beaten[b.trainerId] = true
        local need = opts.only or f.trainersOn(maps)
        if not need or #need == 0 then return end
        for _, t in ipairs(need) do if not s.beaten[t] then return end end
        return true
      end,
    }, function(s) s.beaten, s.broken = nil, true end, with({ category = "CHALLENGE",
      note = ("Go in with nothing above level %d, then beat the gym in SET battle style without leaving."):format(cap) },
      extra))
  end

  -- The Elite Four and the Champion in one visit. The run starts at the
  -- first room with nothing above `cap`; leaving the League, a loss, the
  -- SHIFT style or a level over the cap ends it.
  function L.leagueVisit(id, ra, title, elite, champion, cap, opts, extra)
    opts = opts or {}
    local want = {}
    for _, e in ipairs(elite) do want[e] = true end
    want[champion] = true
    return L.tracker(id, ra, title, {
      ["map.entered"] = function(s, ev, f)
        local here = type(ev) == "table" and tostring(ev.mapId or "") or ""
        if here == "POKEMON_LEAGUE_WILL_ROOM" and not tostring(ev.fromMapId or ""):match("^POKEMON_LEAGUE_%a+_ROOM") then
          s.beaten, s.broken = {}, not (setStyle(f) and capOk(f, cap))
        elseif not here:match("^POKEMON_LEAGUE_") then
          s.beaten, s.broken = nil, true
        end
      end,
      ["battle.ended"] = function(s, ev, f, ctx)
        local b = ctx.battle
        if not (s.beaten and b and want[b.trainerId]) or s.broken then return end
        if not (ev and ev.result == "win") or not (setStyle(f) and capOk(f, cap)) then s.broken = true return end
        if opts.noItems and b.itemsUsed then s.broken = true return end
        s.beaten[b.trainerId] = true
        for t in pairs(want) do if not s.beaten[t] then return end end
        return true
      end,
    }, function(s) s.beaten, s.broken = nil, true end, with({ category = "LEAGUE",
      note = ("From Will's room in one go: SET battle style, nothing above level %d."):format(cap) }, extra))
  end

  return L
end

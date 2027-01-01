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

  return L
end

-- rules/gen5_official.lua
-- Detectors for the RetroAchievements lists of Black (118) and White (72).
-- Black and White have no decompiled names, so species and trainers go by
-- number here: National Dex numbers, and the cartridge's trainer numbers
-- (names from its own text, bank 190). Area sweeps read data/gen5_bw.lua.
-- Facts come from adapters/gen5.lua; L is rules/gen3_lib.lua.
-- ------------------

return function(L)
  local out = {}
  local function add(r) out[#out + 1] = r end
  local with = L.with
  local function both(b, w)
    local t = {}
    if b then t.black = b end
    if w then t.white = w end
    return t
  end

  -- ------------------ helpers
  local function beaten(id, ra, title, trainers, extra)
    return L.state(id, ra, title, function(f)
      for _, t in ipairs(trainers) do if f.trainerBeaten(t) then return true end end
      return false
    end, with({ category = "BATTLE" }, extra))
  end

  -- A win against a trainer called `name` somewhere in `place` (the place
  -- name the game shows). Story fights the game can't skip also count once
  -- the story is past them: fallback(f) says when.
  local function story(id, ra, title, name, place, fallback, extra)
    local rule = L.onEvent(id, ra, title, "battle.ended", function(ev, f, ctx)
      local b = ctx.battle
      if not (b and ev and ev.result == "win" and b.trainerName == name) then return false end
      return place == nil or f.placeOf(ctx.map) == place
    end, with({ category = "STORY" }, extra))
    rule.check = fallback
    return rule
  end
  local function badges(n) return function(f) return f.badgeCount() >= n end end

  local function caught(id, ra, title, species, test, extra)
    local rule = L.onEvent(id, ra, title, "pokemon.caught", function(ev, f, ctx)
      if type(ev) ~= "table" then return false end
      local num = type(ev.mon) == "table" and tonumber(ev.mon.id or ev.mon.species) or nil
      local name = tostring(ev.species or ""):upper()
      if num ~= species and name ~= tostring(species) then return false end
      return test == nil or test(ev, f, ctx) == true
    end, with({ category = "POKEMON" }, extra))
    if test == nil then rule.check = function(f) return f.owns(species) end end
    return rule
  end

  local function owns(id, ra, title, list, extra)
    return L.state(id, ra, title, function(f)
      for _, s in ipairs(list) do if f.owns(s) then return true end end
      return false
    end, with({ category = "POKEMON" }, extra))
  end

  -- A trade's Pokémon in the party or the Boxes, with someone else's ID.
  local function traded(id, ra, title, list, extra)
    return L.state(id, ra, title, function(f)
      local p = f.player()
      local want = {}
      for _, s in ipairs(list) do want[s] = true end
      return f.anyMon(function(species, m)
        return want[species] and tonumber(m.otId) ~= nil and tonumber(m.otId) ~= tonumber(p.trainerId)
      end)
    end, with({ category = "TRADES", fidelity = "interpretation",
                note = "Counts a Pokémon of that kind from another Trainer in your party or Boxes." }, extra))
  end

  -- caught from the National Dex in [from, to], at least n
  local function dexRange(id, ra, title, from, to, n, extra)
    return L.state(id, ra, title, function(f)
      local c = 0
      for s = from, to do if f.owns(s) then c = c + 1 end end
      if c >= n then return true end
      return c
    end, with({ category = "POKEDEX", goal = n, unit = "POKEMON", fidelity = "interpretation" }, extra))
  end

  local function area(id, ra, title, places, kinds, skip, extra)
    return L.state(id, ra, title, function(f)
      local done, total = f.places(places, kinds, skip)
      if total == 0 then return false end
      if done >= total then return true end
      return math.floor(done * 100 / total)
    end, with({ category = "COMPLETION", goal = 100, unit = "PCT", fidelity = "interpretation" }, extra))
  end

  -- ------------------ badges
  local BADGES = {
    { "Trio", 511889, 108987 }, { "Basic", 511892, 108988 }, { "Insect", 511893, 108989 },
    { "Bolt", 511897, 108990 }, { "Quake", 511899, 108991 }, { "Jet", 511902, 108992 },
    { "Freeze", 511904, 108993 }, { "Legend", 511906, 108994 },
  }
  for i, b in ipairs(BADGES) do
    add(L.state("g5o_badge" .. i, both(b[2], b[3]), "Badge: " .. b[1], function(f) return f.badge(i) end,
      { category = "GYMS" }))
  end

  -- ------------------ story (Black)
  local started = function(f) return f.partySize() > 0 end
  add(story("g5o_bedroom", both(511885), "Bianca and Cheren at home", "Bianca", nil, started))
  add(story("g5o_n1", both(511886), "N in Accumula Town", "N", "Accumula Town", badges(1)))
  add(story("g5o_bianca_r2", both(511887), "Bianca on Route 2", "Bianca", "Route 2", badges(1)))
  add(story("g5o_cheren_school", both(511888), "Cheren at the Trainers' School", "Cheren", "Striaton City", badges(1)))
  add(story("g5o_cheren_r3", both(511890), "Cheren on Route 3", "Cheren", "Route 3", badges(2)))
  add(story("g5o_n2", both(511891), "N in Nacrene City", "N", "Nacrene City", badges(3)))
  add(story("g5o_bianca_castelia", both(511894), "Bianca in Castelia City", "Bianca", "Castelia City", badges(4)))
  add(story("g5o_cheren_r4", both(511895), "Cheren on Route 4", "Cheren", "Route 4", badges(4)))
  add(story("g5o_n3", both(511896), "N in Nimbasa City", "N", "Nimbasa City", badges(5)))
  add(story("g5o_cheren_r5", both(511898), "Cheren on Route 5", "Cheren", "Route 5", badges(5)))
  add(story("g5o_bianca_driftveil", both(511900), "Bianca in Driftveil City", "Bianca", "Driftveil City", badges(6)))
  add(story("g5o_n4", both(511901), "N at Chargestone Cave", "N", "Chargestone Cave", badges(6)))
  add(story("g5o_cheren_twist", both(511903), "Cheren in Twist Mountain", "Cheren", "Twist Mountain", badges(7)))
  add(story("g5o_bianca_tubeline", both(511905), "Bianca near Tubeline Bridge", "Bianca", nil, badges(8)))
  -- The story's end: flag 0x960, which the engine reads as the game cleared
  -- (src/core/game5/Lifecycle.lua). Story, gym and League battles aren't kept
  -- in the list of beaten trainers, so the rest are won with the mod on.
  local cleared = function(f) return f.flag(0x960) end
  add(story("g5o_cheren_legend", both(511907), "Cheren after the Legend Badge", "Cheren", "Route 10", cleared))
  add(caught("g5o_reshiram", both(511908), "Reshiram", 643))
  add(story("g5o_n_castle", both(511909), "N in his castle", "N", "N's Castle", cleared))
  add(story("g5o_ghetsis", both(511910, 108995), "Ghetsis", "Ghetsis", nil, cleared))
  add(story("g5o_cheren_vr", both(511911), "Cheren on Victory Road", "Cheren", "Victory Road", nil))
  add(L.state("g5o_alder", both(511912), "The Hall of Fame", function(f)
    local pg = f.player().services
    pg = type(pg) == "table" and pg.postgame or nil
    return type(pg) == "table" and type(pg.hallOfFame) == "table" and next(pg.hallOfFame) ~= nil
  end, { category = "LEAGUE" }))
  -- After the story, Bianca and Cheren bring their strongest teams.
  local function after(name, place)
    return function(ev, f, ctx)
      local b = ctx.battle
      return b ~= nil and ev and ev.result == "win" and b.trainerName == name and f.flag(0x960)
        and (place == nil or f.placeOf(ctx.map) == place)
    end
  end
  add(L.onEvent("g5o_bianca_nuvema", both(511913, 108999), "Bianca's strongest team", "battle.ended",
    after("Bianca", "Nuvema Town"), { category = "BATTLE" }))
  add(L.onEvent("g5o_cheren_strongest", both(nil, 108998), "Cheren's strongest team", "battle.ended",
    after("Cheren", "Nuvema Town"), { category = "BATTLE" }))
  add(L.state("g5o_foreign", both(nil, 109010), "A Hall of Fame team from abroad", function(f)
    local pg = f.player().services
    pg = type(pg) == "table" and pg.postgame or nil
    for _, entry in pairs(type(pg) == "table" and type(pg.hallOfFame) == "table" and pg.hallOfFame or {}) do
      local ok, n = true, 0
      for _, m in pairs(type(entry) == "table" and type(entry.party) == "table" and entry.party or {}) do
        n = n + 1
        if (tonumber(m.id) or 0) >= 494 then ok = false end
      end
      if ok and n > 0 then return true end
    end
    return false
  end, { category = "LEAGUE", note = "Counts a Hall of Fame team with no Pokémon from Unova." }))
  add(story("g5o_cynthia", both(511914, 109000), "Cynthia", "Cynthia", "Undella Town", nil))
  add(story("g5o_morimoto", both(511915, 109002), "GAME FREAK's Morimoto", "Morimoto", nil, nil))

  -- ------------------ White's story
  add(L.state("g5o_started", both(nil, 108986), "The journey starts", started, { category = "STORY" }))

  -- ------------------ legendaries and special catches
  add(caught("g5o_cobalion", both(511916, 109031), "Cobalion", 638))
  add(caught("g5o_terrakion", both(511917, 109033), "Terrakion", 639))
  add(caught("g5o_virizion", both(511918, 109032), "Virizion", 640))
  add(caught("g5o_tornadus", both(511919), "Tornadus", 641))
  add(caught("g5o_thundurus", both(nil, 109035), "Thundurus", 642))
  add(caught("g5o_zekrom", both(nil, 109034), "Zekrom", 644))
  add(caught("g5o_kyurem", both(511920, 109036), "Kyurem", 646))
  add(caught("g5o_victini", both(nil, 109030), "Victini", 494))
  local function ability(name)
    return function(ev) return type(ev.mon) == "table" and tostring(ev.mon.ability or ""):upper() == name end
  end
  add(caught("g5o_musharna", both(511921, 109028), "Musharna with Telepathy", 518, ability("TELEPATHY")))
  add(caught("g5o_darmanitan", both(511922, 109027), "Darmanitan with Zen Mode", 555, ability("ZEN_MODE")))
  add(caught("g5o_volcarona", both(511923, 109029), "Volcarona in Relic Castle", 637, function(ev, f, ctx)
    return f.placeOf(ctx.map) == "Relic Castle"
  end))

  -- ------------------ fossils: owning what they revive into
  local FOSSILS = {
    { 511924, "Cover or Plume Fossil", { 564, 566 } }, { 511925, "Root Fossil", { 345 } },
    { 511926, "Claw Fossil", { 347 } }, { 511927, "Helix Fossil", { 138 } }, { 511928, "Dome Fossil", { 140 } },
    { 511929, "Old Amber", { 142 } }, { 511930, "Armor Fossil", { 410 } }, { 511931, "Skull Fossil", { 408 } },
  }
  for i, fo in ipairs(FOSSILS) do
    add(owns("g5o_fossil" .. i, both(fo[1]), "Fossil: " .. fo[2], fo[3], {
      fidelity = "interpretation", note = "Counts the Pokémon it revives into in your Pokédex." }))
  end

  -- ------------------ gifts and trades
  add(owns("g5o_monkey", both(511932, 109020), "An elemental monkey", { 511, 513, 515 },
    { category = "GIFTS", fidelity = "interpretation", note = "Counts Pansage, Pansear or Panpour in your Pokédex." }))
  add(owns("g5o_larvesta", both(511933, 109022), "The Ranger's Egg", { 636 },
    { category = "GIFTS", fidelity = "interpretation", note = "Counts Larvesta in your Pokédex." }))
  add(traded("g5o_trade_petilil", both(511935), "Cottonee for Petilil", { 548 }))
  add(traded("g5o_trade_basculin", both(511936), "Minccino for Basculin", { 550 }))
  add(traded("g5o_trade_emolga", both(511937, 109024), "Boldore for Emolga", { 587 }))
  add(traded("g5o_trade_rotom", both(511938, 109025), "Ditto for Rotom", { 479 }))
  add(traded("g5o_trade_munchlax", both(511939, 109026), "Cinccino for Munchlax", { 446 }))
  add(L.state("g5o_trade_white", both(nil, 109023), "Petilil and Minccino traded", function(f)
    local p = f.player()
    local got = {}
    f.anyMon(function(species, m)
      if tonumber(m.otId) ~= tonumber(p.trainerId) then got[species] = true end
      return false
    end)
    return got[546] == true and got[550] == true
  end, { category = "TRADES", fidelity = "interpretation",
         note = "Counts Cottonee and Basculin from other Trainers in your party or Boxes." }))

  -- ------------------ Pokédex
  add(dexRange("g5o_dex_unova", both(511963, 109038), "Unova Pokédex", 494, 649, 130,
    { note = "Counts 130 Unova Pokémon caught." }))
  add(dexRange("g5o_dex_national_b", both(511964), "National Pokédex", 1, 493, 201,
    { note = "Counts 201 caught from before Unova." }))
  add(dexRange("g5o_dex_national_w", both(nil, 109039), "National Pokédex", 1, 493, 202,
    { note = "Counts 202 caught from before Unova." }))

  -- ------------------ TMs and HMs (they're never used up here)
  local MACHINES = {}
  for n = 328, 425 do MACHINES[#MACHINES + 1] = n end -- TM01 to TM92, HM01 to HM06
  for n = 618, 620 do MACHINES[#MACHINES + 1] = n end -- TM93 to TM95
  local function machines(id, ra, title)
    return L.state(id, ra, title, function(f)
      local c = 0
      for _, n in ipairs(MACHINES) do if f.hasItem(n) then c = c + 1 end end
      if c >= #MACHINES then return true end
      return c
    end, { category = "ITEMS", goal = #MACHINES, unit = "TMS" })
  end
  add(machines("g5o_machines", both(506844, 109016), "Every TM and HM"))
  local PLATES = {}
  for n = 298, 313 do PLATES[#PLATES + 1] = n end
  add(L.state("g5o_plates", both(nil, 109013), "Every Plate", function(f)
    local c = 0
    for _, n in ipairs(PLATES) do if f.hasItem(n) then c = c + 1 end end
    if c >= #PLATES then return true end
    return c
  end, { category = "ITEMS", goal = #PLATES, unit = "ITEMS" }))

  -- ------------------ Battle Subway and Musicals (the adventure's own
  -- records, src/core/game5/activities/Subway.lua and Musical.lua)
  local function activities(f)
    local sv = type(f.player().services) == "table" and f.player().services or {}
    return type(sv.activities) == "table" and sv.activities or {}
  end
  -- best streak by line: 67 Single, 68 Super Single, 69 Double, 70 Super
  -- Double, 71 Multi, 72 Super Multi. The bosses wait at the 21st and 49th.
  local SUBWAY = {
    { 511952, nil, "Subway: Single", 67, 21 }, { 511953, 109006, "Subway: Super Single", 68, 49 },
    { 511954, nil, "Subway: Double", 69, 21 }, { 511955, 109007, "Subway: Super Double", 70, 49 },
    { 511956, nil, "Subway: Multi", 71, 21 }, { 511957, nil, "Subway: Super Multi", 72, 49 },
  }
  for i, sw in ipairs(SUBWAY) do
    add(L.state("g5o_subway" .. i, both(sw[1], sw[2]), sw[3], function(f)
      local best = type(activities(f).best) == "table" and activities(f).best or {}
      local n = tonumber(best[sw[4]] or best[tostring(sw[4])]) or 0
      if n >= sw[5] then return true end
      return n
    end, { category = "SUBWAY", goal = sw[5], unit = "WINS",
           note = ("Counts a best streak of %d on that line, the boss's train."):format(sw[5]) }))
  end
  add(L.state("g5o_musical", both(nil, 109018), "A Musical win", function(f)
    return (tonumber(activities(f).wins) or 0) >= 1
  end, { category = "SIDE" }))

  -- ------------------ White's League rematch challenge
  -- After the story, the Elite Four and Alder in one visit: SET style,
  -- nothing above 75, no bag items in the fights, none of the Pokémon the
  -- Battle Subway turns away. The run starts at the first Elite Four fight
  -- and ends on leaving the League.
  local BANNED = { 150, 151, 249, 250, 251, 382, 383, 384, 385, 386, 483, 484, 487, 489, 490, 491, 492, 493,
                   494, 643, 644, 646, 647, 648, 649 }
  local banned = {}
  for _, n in ipairs(BANNED) do banned[n] = true end
  local ELITE = { Shauntal = true, Grimsley = true, Caitlin = true, Marshal = true }
  local function teamOk(f)
    if f.battleStyle() ~= "set" then return false end
    for _, m in ipairs(f.party()) do
      if not m.isEgg and ((m.level or 0) > 75 or banned[m.species]) then return false end
    end
    return true
  end
  add(L.tracker("g5o_league_rematch", both(nil, 109009), "Challenge: League rematch", {
    ["map.entered"] = function(s, ev, f, ctx)
      if s.beaten and f.placeOf(ctx.map) ~= "Pokémon League" then s.beaten = nil end
    end,
    ["battle.started"] = function(s, ev, f, ctx)
      local b = ctx.battle
      local name = b and b.trainerName
      if not (f.flag(0x960) and (ELITE[name] or name == "Alder")) then return end
      if not s.beaten then
        if not ELITE[name] then return end
        s.beaten, s.broken = {}, false
      end
      if not teamOk(f) then s.broken = true end
    end,
    ["battle.ended"] = function(s, ev, f, ctx)
      local b = ctx.battle
      local name = b and b.trainerName
      if not (s.beaten and (ELITE[name] or name == "Alder")) then return end
      if s.broken or not (ev and ev.result == "win") or b.itemsUsed or not teamOk(f) then
        s.beaten = nil
        return
      end
      s.beaten[name] = true
      for e in pairs(ELITE) do if not s.beaten[e] then return end end
      return s.beaten.Alder == true or nil
    end,
  }, function(s) s.beaten = nil end, { category = "LEAGUE",
    note = "After the story, in one visit: SET battle style, nothing above level 75, no bag items, no Pokémon the Battle Subway turns away." }))

  -- ------------------ areas (Black)
  local T, I = { trainers = true }, { items = true, hidden = true }
  local BASEMENT = { 417, 418, 419, 420, 422, 423, 424 } -- the Dreamyard's basement, after the story
  add(area("g5o_tr1", both(506373), "Trainers: Route 2 to Route 3", { "Route 2", "Dreamyard", "Route 3" }, T, BASEMENT))
  add(area("g5o_tr2", both(506374), "Trainers: Pinwheel Forest", { "Pinwheel Forest" }, T))
  add(area("g5o_tr3", both(506375), "Trainers: Route 4 to Relic", { "Route 4", "Desert Resort", "Relic Castle" }, T))
  add(area("g5o_tr4", both(506376), "Trainers: Route 5 to Route 6", { "Route 5", "Cold Storage", "Route 6" }, T))
  add(area("g5o_tr5", both(506377), "Trainers: Chargestone Cave",
    { "Chargestone Cave", "Route 7", "Celestial Tower" }, T))
  add(area("g5o_tr6", both(506378), "Trainers: Route 1 and 17 to 18",
    { "Route 1", "Route 17", "Route 18", "P2 Laboratory", "Mistralton Cave" }, T))
  add(area("g5o_tr7", both(506379), "Trainers: Twist Mountain",
    { "Twist Mountain", "Route 8", "Route 9", "Moor of Icirrus" }, T))
  add(area("g5o_tr8", both(506380), "Trainers: Victory Road", { "Route 10", "Victory Road" }, T))
  add(L.state("g5o_tr9", both(506381), "Trainers: Challenger's Cave", function(f)
    local d1, t1 = f.places({ "Challenger's Cave" }, T)
    local d2 = 0
    for _, t in ipairs(BASEMENT) do if f.trainerBeaten(t) then d2 = d2 + 1 end end
    local done, total = d1 + d2, t1 + #BASEMENT
    if done >= total then return true end
    return math.floor(done * 100 / total)
  end, { category = "COMPLETION", goal = 100, unit = "PCT", fidelity = "interpretation" }))
  add(area("g5o_tr10", both(506555), "Trainers: Route 11 to Route 13",
    { "Route 11", "Village Bridge", "Route 12", "Route 13" }, T))
  add(area("g5o_tr11", both(506556), "Trainers: Undella Bay",
    { "Undella Bay", "Route 14", "Abundant Shrine" }, T))
  add(area("g5o_tr12", both(506557), "Trainers: Route 15 to Route 16",
    { "Route 15", "Marvelous Bridge", "Route 16" }, T))
  local ITEM_AREAS = {
    { 506841, { "Route 2", "Striaton City", "Route 3" } },
    { 506972, { "Nacrene City", "Pinwheel Forest", "Castelia City" } },
    { 507362, { "Route 4", "Desert Resort", "Relic Castle", "Nimbasa City" } },
    { 507380, { "Route 5", "Driftveil City", "Cold Storage", "Route 6", "Chargestone Cave" } },
    { 507432, { "Mistralton City", "Route 7", "Celestial Tower", "Twist Mountain" } },
    { 507433, { "Icirrus City", "Dragonspiral Tower", "Route 8", "Moor of Icirrus" } },
    { 507436, { "Route 9", "Challenger's Cave", "Opelucid City", "Route 10", "Victory Road" } },
    { 507437, { "Route 11", "Village Bridge", "Route 12", "Lacunosa Town" } },
    { 507438, { "Route 13", "Route 14", "Giant Chasm", "Abundant Shrine", "Undella Town", "Undella Bay" } },
    { 507528, { "Route 15", "Route 16", "Lostlorn Forest" } },
    { 507529, { "Route 17", "Route 18", "Mistralton Cave" } },
    { 507536, { "Route 1", "Dreamyard", "Wellspring Cave" } },
  }
  for i, a in ipairs(ITEM_AREAS) do
    add(area("g5o_items" .. i, both(a[1]), "Items: " .. a[2][1], a[2], I))
  end

  return out
end

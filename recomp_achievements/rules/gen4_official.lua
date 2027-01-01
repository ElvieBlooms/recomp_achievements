-- rules/gen4_official.lua
-- Detectors for the RetroAchievements lists of HeartGold (125) and SoulSilver
-- (236). RA lists the two games apart, so one rule often links both ids.
-- Titles are the mod's own short names; with the RA catalogs installed the
-- menu shows RA's text instead. Most entries read pret flags, badges, the
-- Pokédex and the bag from the live adventure (adapters/gen4.lua).
-- ------------------

return function(L)
  local out = {}
  local with = L.with
  local function add(r) out[#out + 1] = r end
  local function both(hg, ss)
    local t = {}
    if hg then t.heartgold = hg end
    if ss then t.soulsilver = ss end
    return t
  end

  -- ------------------ gyms
  local JOHTO = {
    { "Falkner", 124887, 623706 }, { "Bugsy", 124888, 623707 }, { "Whitney", 124889, 623708 },
    { "Morty", 124890, 623709 }, { "Chuck", 124891, 623710 }, { "Jasmine", 124892, 623711 },
    { "Pryce", 124893, 623712 }, { "Clair", 124894, 623713 },
  }
  for i, g in ipairs(JOHTO) do
    add(L.badge4("g4o_badge" .. i, both(g[2], g[3]), "Badge: " .. g[1], i - 1))
  end
  local KANTO = {
    { "Brock", 125184, 623714 }, { "Misty", 125181, 623715 }, { "Lt. Surge", 125179, 623716 },
    { "Erika", 125182, 623717 }, { "Janine", 125183, 623718 }, { "Sabrina", 125180, 623719 },
    { "Blaine", 125185, 623720 }, { "Blue", 125186, 623721 },
  }
  for i, g in ipairs(KANTO) do
    add(L.badge4("g4o_kbadge" .. i, both(g[2], g[3]), "Badge: " .. g[1], i + 7))
  end

  -- ------------------ gym challenges
  -- { leader, HeartGold challenge id, SoulSilver challenge id, level cap,
  --   gym maps, types SoulSilver bans, SoulSilver only asks for the leader }
  local LEADERS = {
    { "TRAINER_LEADER_FALKNER_FALKNER", 119420, 634785, 13, { "VIOLET_GYM" }, { "ROCK" } },
    { "TRAINER_LEADER_BUGSY_BUGSY", 119438, 636093, 17, { "AZALEA_GYM", "AZALEA_GYM_ENTRANCE" }, { "ROCK", "FLYING", "FIRE" } },
    { "TRAINER_LEADER_WHITNEY", 120238, 636094, 19, { "GOLDENROD_GYM" }, { "FIGHTING", "ROCK", "GHOST" } },
    { "TRAINER_LEADER_MORTY_MORTY", 120382, 636095, 25, { "ECRUTEAK_GYM" }, { "GHOST", "PSYCHIC", "NORMAL" } },
    { "TRAINER_LEADER_CHUCK_CHUCK", 120389, 636096, 31, { "CIANWOOD_GYM" }, { "FLYING", "PSYCHIC" } },
    { "TRAINER_LEADER_JASMINE_JASMINE", 120391, 636104, 35, { "OLIVINE_GYM" }, { "FIRE", "FIGHTING", "GROUND" }, true },
    { "TRAINER_LEADER_PRYCE_PRYCE", 121219, 636105, 34, { "MAHOGANY_GYM_ROOM_1", "MAHOGANY_GYM_ROOM_2", "MAHOGANY_GYM_LEADER_ROOM" }, { "FIRE", "FIGHTING", "ROCK" } },
    { "TRAINER_LEADER_CLAIR_CLAIR", 121657, 636177, 41, { "BLACKTHORN_GYM" }, { "ICE", "ELECTRIC" } },
    { "TRAINER_LEADER_BROCK_BROCK", 123270, 636178, 54, { "PEWTER_GYM" }, { "WATER", "GRASS" } },
    { "TRAINER_LEADER_MISTY_MISTY", 123271, 636179, 54, { "CERULEAN_GYM" }, { "GRASS", "ELECTRIC" } },
    { "TRAINER_LEADER_LT_SURGE_LT__SURGE", 123272, 636180, 53, { "VERMILION_GYM" }, { "ROCK", "GROUND" } },
    { "TRAINER_LEADER_ERIKA_ERIKA", 123273, 636181, 56, { "CELADON_GYM" }, { "FIRE", "ICE" } },
    { "TRAINER_LEADER_JANINE_JANINE", 123274, 636182, 50, { "FUCHSIA_GYM" }, { "GROUND", "FIRE", "PSYCHIC" } },
    { "TRAINER_LEADER_SABRINA_SABRINA", 123275, 636184, 55, { "SAFFRON_GYM" }, { "GHOST", "DARK" } },
    { "TRAINER_LEADER_BLAINE_BLAINE", 123276, 636185, 59, { "SEAFOAM_ISLANDS_CINNABAR_GYM" }, { "WATER", "ROCK", "GROUND" } },
    { "TRAINER_LEADER_BLUE_BLUE", 123415, 636208, 60, { "VIRIDIAN_GYM" }, nil },
  }
  for i, g in ipairs(LEADERS) do
    add(L.cleanWin("g4o_clean" .. i, both(g[2]), "Challenge: gym " .. i, g[1], g[4]))
    add(L.gymRun("g4o_run" .. i, both(nil, g[3]), "Challenge: gym " .. i, g[5], g[4],
      { noTypes = g[6], only = g[7] and { g[1] } or nil, noItems = g[6] == nil }))
  end
  local ELITE1 = { "TRAINER_ELITE_FOUR_WILL_WILL", "TRAINER_ELITE_FOUR_KOGA_KOGA",
                   "TRAINER_ELITE_FOUR_BRUNO_BRUNO", "TRAINER_ELITE_FOUR_KAREN_KAREN" }
  local ELITE2 = { "TRAINER_ELITE_FOUR_WILL_WILL_2", "TRAINER_ELITE_FOUR_KOGA_KOGA_2",
                   "TRAINER_ELITE_FOUR_BRUNO_BRUNO_2", "TRAINER_ELITE_FOUR_KAREN_KAREN_2" }
  add(L.leagueVisit("g4o_league_run1", both(122018), "Challenge: League", ELITE1, "TRAINER_CHAMPION_LANCE", 45))
  add(L.leagueVisit("g4o_league_run2", both(123425), "Challenge: League rematch", ELITE2, "TRAINER_CHAMPION_LANCE_2", 70))
  add(L.leagueVisit("g4o_league_run1_ss", both(nil, 636212), "Challenge: League", ELITE1, "TRAINER_CHAMPION_LANCE", 45,
    { noItems = true }))
  add(L.leagueVisit("g4o_league_run2_ss", both(nil, 636213), "Challenge: League rematch", ELITE2,
    "TRAINER_CHAMPION_LANCE_2", 70, { noItems = true }))

  -- ------------------ Fighting Dojo
  -- The leaders' rematch teams (TRAINER_LEADER_*_2) in Saffron's dojo.
  local DOJO = {
    { "FALKNER_FALKNER", 125187, 634786 }, { "BUGSY_BUGSY", 125188, 636190 }, { "WHITNEY", 125189, 636191 },
    { "MORTY_MORTY", 125190, 636192 }, { "CHUCK_CHUCK", 125191, 636193 }, { "JASMINE_JASMINE", 125192, 636194 },
    { "PRYCE_PRYCE", 125193, 636195 }, { "CLAIR_CLAIR", 125194, 636196 }, { "BROCK_BROCK", 125195, 636197 },
    { "MISTY_MISTY", 125196, 636198 }, { "LT_SURGE_LT__SURGE", 125197, 636199 }, { "ERIKA_ERIKA", 125198, 636200 },
    { "JANINE_JANINE", 125199, 636201 }, { "SABRINA_SABRINA", 125200, 636202 }, { "BLAINE_BLAINE", 125201, 636203 },
    { "BLUE_BLUE", 125202, 636204 },
  }
  local dojoAll = {}
  -- SoulSilver: only non-legendary Johto Pokémon, nothing above 60, no bag items
  local LEGENDS = { ARTICUNO = true, ZAPDOS = true, MOLTRES = true, MEWTWO = true, MEW = true, RAIKOU = true,
                    ENTEI = true, SUICUNE = true, LUGIA = true, HO_OH = true, CELEBI = true }
  local function johtoTeam(f)
    local johto = {}
    for _, n in ipairs(f.data().johto or {}) do johto[n] = true end
    for _, m in ipairs(f.party()) do
      local num = m.raw and tonumber(m.raw.species)
      if not m.isEgg and (not johto[num] or LEGENDS[m.species] or (m.level or 0) > 60) then return false end
    end
    return true
  end
  for i, d in ipairs(DOJO) do
    local who = "TRAINER_LEADER_" .. d[1] .. "_2"
    dojoAll[#dojoAll + 1] = who
    add(L.flag("g4o_dojo" .. i, both(d[2]), "Dojo: leader " .. i, who, { category = "BATTLE" }))
    add(L.beatTrainer("g4o_dojo_ss" .. i, both(nil, d[3]), "Dojo: leader " .. i, who, function(b, f)
      return johtoTeam(f) and not b.itemsUsed
    end, { category = "CHALLENGE" }))
  end
  add(L.tracker("g4o_dojo_all", both(125203), "Dojo: all sixteen", {
    ["map.entered"] = function(s, ev)
      if type(ev) == "table" and ev.mapId ~= "SAFFRON_FIGHTING_DOJO" then s.beaten = {} end
    end,
    ["battle.ended"] = function(s, ev, f, ctx)
      local b = ctx.battle
      if not (b and ev and ev.result == "win" and ctx.map == "SAFFRON_FIGHTING_DOJO") then return end
      s.beaten = s.beaten or {}
      s.beaten[b.trainerId] = true
      local n = 0
      for _, t in ipairs(dojoAll) do if s.beaten[t] then n = n + 1 end end
      return n >= #dojoAll or nil
    end,
  }, function(s) s.beaten = {} end, { category = "BATTLE", note = "All sixteen without leaving the dojo." }))

  -- ------------------ league
  add(L.flag("g4o_league1", both(125178, 640485), "Hall of Fame", "FLAG_GAME_CLEAR",
    { category = "LEAGUE" }))
  add(L.flag("g4o_league2", both(125204, 640486), "Hall of Fame, round two", "TRAINER_CHAMPION_LANCE_2",
    { category = "LEAGUE" }))
  add(L.flag("g4o_red", both(125205, 636238), "Red on Mt. Silver", "TRAINER_PKMN_TRAINER_RED_RED",
    { category = "LEAGUE" }))
  add(L.flag("g4o_clair_lance", both(125796, 647011), "Clair and Lance", "TRAINER_CHAMPION_LANCE_3",
    { category = "BATTLE" }))
  add(L.flag("g4o_cal", both(nil, 637005), "Cal at the Trainer House", "FLAG_HIDE_TRAINER_HOUSE_CAL_0",
    { category = "BATTLE", fidelity = "interpretation",
      note = "Counts once Cal's first Trainer House battle is won." }))

  -- ------------------ legendaries
  add(L.caught("g4o_hooh", both(125540, 623742), "Ho-Oh", "HO_OH", { noMasterBall = true }))
  add(L.caught("g4o_lugia", both(125541, 623741), "Lugia", "LUGIA", { noMasterBall = true }))
  add(L.ownsAll("g4o_beasts", both(125440), "Raikou, Entei and Suicune", { "RAIKOU", "ENTEI", "SUICUNE" }))
  add(L.caught("g4o_suicune", both(nil, 623743), "Suicune", "SUICUNE"))
  add(L.caught("g4o_raikou", both(nil, 637184), "Raikou", "RAIKOU"))
  add(L.caught("g4o_entei", both(nil, 637183), "Entei", "ENTEI"))
  add(L.caught("g4o_mewtwo", both(125452), "Mewtwo", "MEWTWO", { noMasterBall = true }))
  add(L.caught("g4o_mewtwo_ss", both(nil, 623744), "Mewtwo", "MEWTWO"))
  add(L.ownsAll("g4o_birds", both(125539), "Articuno, Zapdos and Moltres", { "ARTICUNO", "ZAPDOS", "MOLTRES" }))
  add(L.caught("g4o_articuno", both(nil, 623745), "Articuno", "ARTICUNO"))
  add(L.caught("g4o_zapdos", both(nil, 623746), "Zapdos", "ZAPDOS"))
  add(L.caught("g4o_moltres", both(nil, 623747), "Moltres", "MOLTRES"))
  add(L.caught("g4o_latias", both(125538), "Latias", "LATIAS", { noMasterBall = true }))
  add(L.caught("g4o_latios", both(nil, 637185), "Latios", "LATIOS"))
  add(L.caught("g4o_kyogre", both(125537), "Kyogre", "KYOGRE", { noMasterBall = true }))
  add(L.caught("g4o_groudon", both(nil, 623748), "Groudon", "GROUDON"))

  -- ------------------ Pokédex
  add(L.johtoAtLeast("g4o_dex_johto", both(123895, 637030), "Johto Pokédex", 221, {
    fidelity = "interpretation",
    note = "Counts 221 caught in the Johto Pokédex; RA counts the 221 that can be caught in this game." }))
  add(L.dexAtLeast("g4o_dex_national_hg", both(123898), "National Pokédex", 373, {
    fidelity = "interpretation", note = "Counts 373 caught in the National Pokédex." }))
  add(L.dexAtLeast("g4o_dex_national_ss", both(nil, 637031), "National Pokédex", 371, {
    fidelity = "interpretation", note = "Counts 371 caught in the National Pokédex." }))

  -- ------------------ items
  local INCENSES = { "SEA_INCENSE", "LAX_INCENSE", "ROCK_INCENSE", "ODD_INCENSE", "FULL_INCENSE",
                     "WAVE_INCENSE", "ROSE_INCENSE", "LUCK_INCENSE", "PURE_INCENSE" }
  local PLATES = { "FLAME_PLATE", "SPLASH_PLATE", "ZAP_PLATE", "MEADOW_PLATE", "ICICLE_PLATE", "FIST_PLATE",
                   "TOXIC_PLATE", "EARTH_PLATE", "SKY_PLATE", "MIND_PLATE", "INSECT_PLATE", "STONE_PLATE",
                   "SPOOKY_PLATE", "DRACO_PLATE", "DREAD_PLATE", "IRON_PLATE" }
  local FLUTES = { "BLUE_FLUTE", "YELLOW_FLUTE", "RED_FLUTE", "BLACK_FLUTE", "WHITE_FLUTE" }
  add(L.allItems("g4o_incenses", both(125679, 626570), "Every Incense", INCENSES,
    { fidelity = "interpretation", note = "Counts the nine Incenses in the bag at once." }))
  add(L.allItems("g4o_plates", both(125690, 648476), "Every Plate", PLATES,
    { fidelity = "interpretation", note = "Counts the sixteen Plates in the bag at once." }))
  add(L.allItems("g4o_flutes", both(121890, 626571), "Every Flute", FLUTES,
    { fidelity = "interpretation", note = "Counts the five colored Flutes in the bag at once." }))
  add(L.allItems("g4o_rods", both(nil, 636922), "All three rods", { "OLD_ROD", "GOOD_ROD", "SUPER_ROD" }))
  add(L.hasItem("g4o_bicycle", both(nil, 636240), "Bicycle", "BICYCLE", { category = "ITEMS" }))
  add(L.hasItem("g4o_pass", both(nil, 646994), "Magnet Train Pass", "PASS", { category = "ITEMS" }))
  add(L.flag("g4o_dowsing", both(nil, 623740), "Dowsing MCHN", "FLAG_GOT_DOWSING_MACHINE", { category = "ITEMS" }))
  add(L.flag("g4o_exp_share", both(nil, 646993), "Exp. Share", "FLAG_EXCHANGED_RED_SCALE", { category = "ITEMS" }))
  add(L.hasItem("g4o_gb_sounds", both(125006, 637029), "GB Sounds", "GB_SOUNDS", { category = "ITEMS" }))
  add(L.flag("g4o_lucky_punch", both(125282, 623752), "Lucky Punch", "FLAG_GOT_LUCKY_PUNCH_FROM_ROUTE_14_WOMAN",
    { category = "ITEMS" }))

  -- ------------------ TMs from people
  local TMS = {
    { "g4o_tm05", 623732, "TM05 Roar", "FLAG_GOT_TM05_FROM_ROUTE_32_MAN" },
    { "g4o_tm10", 623733, "TM10 Hidden Power", "FLAG_GOT_TM10_FROM_LAKE_OF_RAGE_MAN" },
    { "g4o_tm11", 623734, "TM11 Sunny Day", "FLAG_GOT_TM11_FROM_RADIO_TOWER_WOMAN" },
    { "g4o_tm37", 623735, "TM37 Sandstorm", "FLAG_GOT_TM37_FROM_ROUTE_27_WOMAN" },
    { "g4o_tm36", 623736, "TM36 Sludge Bomb", "FLAG_GOT_TM36_FROM_ROUTE_43_GUARD" },
    { "g4o_tm47", 623737, "TM47 Steel Wing", "FLAG_GOT_TM47_FROM_ROUTE_28_CELEBRITY" },
    { "g4o_tm83", 623738, "TM83 Natural Gift", "FLAG_GOT_TM83_FROM_MOOMOO_FARM_WOMAN" },
    { "g4o_tm85", 623739, "TM85 Dream Eater", "FLAG_GOT_TM85_FROM_VIRIDIAN_CITY_MAN" },
  }
  for _, t in ipairs(TMS) do add(L.flag(t[1], both(nil, t[2]), t[3], t[4], { category = "ITEMS" })) end

  -- ------------------ gifts
  add(L.flag("g4o_eevee", both(nil, 623750), "Eevee from Bill", "FLAG_GOT_EEVEE_FROM_BILL", { category = "GIFTS" }))
  add(L.flag("g4o_shuckle", both(nil, 638392), "Shuckie", "FLAG_GOT_LOAN_SHUCKLE", { category = "GIFTS" }))
  add(L.flag("g4o_tyrogue", both(nil, 623751), "Tyrogue", "FLAG_GOT_TYROGUE_FROM_KARATE_KING", { category = "GIFTS" }))
  add(L.anyFlag("g4o_dratini", both(nil, 648046), "Dratini from the elders",
    { "FLAG_GOT_DRATINI_FROM_MASTER_JUST_NOW", "FLAG_GOT_DRATINI_FROM_MASTER_LONG_AGO" }, { category = "GIFTS" }))
  add(L.flag("g4o_hoenn_starter", both(nil, 636239), "Hoenn starter", "FLAG_GOT_HOENN_STARTER_FROM_STEVEN",
    { category = "GIFTS" }))
  add(L.flag("g4o_everstone", both(nil, 623749), "Everstone from Elm", "FLAG_GOT_EVERSTONE_FROM_ELM",
    { category = "GIFTS" }))
  add(L.flag("g4o_leaf", both(nil, 637866), "A Shiny Leaf", "FLAG_SHOWED_FRIEND_A_SHINY_LEAF",
    { category = "SIDE" }))

  -- ------------------ trades
  local TRADES = {
    { "g4o_trade_onix", 623722, "Bellsprout for Onix", "FLAG_TRADE_VIOLET_CITY_BELLSPROUT_ONIX" },
    { "g4o_trade_machop", 623723, "Drowzee for Machop", "FLAG_TRADE_GOLDENROD_CITY_DROWZEE_MACHOP" },
    { "g4o_trade_voltorb", 623724, "Krabby for Voltorb", "FLAG_TRADE_OLIVINE_CITY_KRABBY_VOLTORB" },
    { "g4o_trade_dodrio", 623725, "Dragonair for Dodrio", "FLAG_TRADE_BLACKTHORN_CITY_DRAGONAIR_DODRIO" },
    { "g4o_trade_xatu", 623726, "Haunter for Xatu", "FLAG_TRADE_PEWTER_CITY_HAUNTER_XATU" },
    { "g4o_trade_magneton", 623727, "Dugtrio for Magneton", "FLAG_TRADE_POWER_PLANT_DUGTRIO_MAGNETON" },
    { "g4o_trade_pikachu", 623728, "Pikachu for Pikachu", "FLAG_TRADE_LT_SURGE_PIKACHU" },
    { "g4o_trade_beldum", 623729, "Forretress for Beldum", "FLAG_TRADE_STEVEN_FORRETRESS_BELDUM" },
    { "g4o_trade_rhyhorn", 623730, "Bonsly for Rhyhorn", "FLAG_TRADE_BROCK_BONSLY_RHYHORN" },
    { "g4o_trade_steelix", 623731, "Steelix from Jasmine", "FLAG_TRADE_JASMINE_STEELIX" },
  }
  local tradeFlags = {}
  for _, t in ipairs(TRADES) do
    add(L.flag(t[1], both(nil, t[2]), t[3], t[4], { category = "TRADES" }))
    tradeFlags[#tradeFlags + 1] = t[4]
  end
  add(L.allFlags("g4o_trades", both(125794), "All ten trades", tradeFlags, { category = "TRADES", unit = "TRADES" }))

  -- ------------------ Battle Frontier
  -- VAR_*_PRINT_PROGRESS is 2 once the Silver Print is handed over, 4 for
  -- the Gold (pret scr_seq_0069, scr_seq_0003).
  local PRINTS = {
    { "Tower", "VAR_BATTLE_TOWER_PRINT_PROGRESS", 125692, 125693, 636912, 636913 },
    { "Factory", "VAR_BATTLE_FACTORY_PRINT_PROGRESS", 125694, 125695, 636914, 636915 },
    { "Hall", "VAR_BATTLE_HALL_PRINT_PROGRESS", 125696, 125697, 636916, 636917 },
    { "Castle", "VAR_BATTLE_CASTLE_PRINT_PROGRESS", 125698, 125699, 636918, 636919 },
    { "Arcade", "VAR_BATTLE_ARCADE_PRINT_PROGRESS", 125700, 125701, 636920, 636921 },
  }
  for _, pr in ipairs(PRINTS) do
    local stem = "g4o_" .. pr[1]:lower()
    add(L.var(stem .. "_silver", both(pr[3], pr[5]), "Battle " .. pr[1] .. ": Silver Print", pr[2], 2,
      { category = "FRONTIER" }))
    add(L.var(stem .. "_gold", both(pr[4], pr[6]), "Battle " .. pr[1] .. ": Gold Print", pr[2], 4,
      { category = "FRONTIER" }))
  end

  -- ------------------ Ruins of Alph
  add(L.var("g4o_unown_report", both(125790, 647466), "Unown Report", "VAR_UNOWN_REPORT_LEVEL", 8,
    { category = "PUZZLES" }))
  add(L.allFlags("g4o_alph", both(124350, 647321), "Ruins of Alph puzzles", {
    "FLAG_SYS_ALPH_PUZZLE_KABUTO", "FLAG_SYS_ALPH_PUZZLE_AERODACTYL", "FLAG_SYS_ALPH_PUZZLE_OMANYTE",
    "FLAG_SYS_ALPH_PUZZLE_HO_OH", "FLAG_OPENED_ALPH_ESCAPE_ROPE_SECRET_ROOM", "FLAG_OPENED_ALPH_FLASH_SECRET_ROOM",
    "FLAG_OPENED_ALPH_WATER_STONE_SECRET_ROOM", "FLAG_OPENED_ALPH_HO_OH_SECRET_ROOM",
  }, { category = "PUZZLES", unit = "PUZZLES", fidelity = "interpretation",
       note = "Counts the four sliding puzzles and the four walls that open." }))

  -- ------------------ people
  add(L.allFlags("g4o_siblings", both(125791, 637006), "The Week Siblings", {
    "FLAG_GOT_SHARP_BEAK_FROM_MONICA", "FLAG_GOT_TWISTEDSPOON_FROM_TUSCANY", "FLAG_GOT_BLACK_BELT_FROM_WESLEY",
    "FLAG_GOT_HARD_STONE_FROM_ARTHUR", "FLAG_GOT_POISON_BARB_FROM_FRIEDA", "FLAG_GOT_SOFT_SAND_FROM_SANTOS",
    "FLAG_GOT_MAGNET_FROM_SUNNY",
  }, { category = "SIDE", unit = "GIFTS" }))
  add(L.var("g4o_magikarp", both(124351, 637864), "A big Magikarp", "VAR_MAGIKARP_SIZE_RECORD", 1,
    { category = "SIDE", fidelity = "interpretation", note = "Counts once the Fishing Guru keeps a record." }))
  add(L.var("g4o_buena", both(nil, 648183), "Buena's number", "VAR_BLUE_CARD_POINTS", 30,
    { category = "SIDE", fidelity = "interpretation", note = "Counts 30 points on the Blue Card." }))
  add(L.flag("g4o_snorlax", both(nil, 648042), "Snorlax wakes up", "FLAG_HIDE_ROUTE_11_SNORLAX",
    { category = "SIDE", fidelity = "interpretation", note = "Counts once the Route 11 Snorlax has gone." }))

  -- ------------------ where you catch them
  local function caughtIn(id, ra, title, species, mapPrefix)
    return L.onEvent(id, ra, title, "pokemon.caught", function(ev, f, ctx)
      return type(ev) == "table" and tostring(ev.species or ""):upper() == species
        and tostring(ctx.map or ""):sub(1, #mapPrefix) == mapPrefix
    end, { category = "POKEMON" })
  end
  add(caughtIn("g4o_safari_riolu", both(nil, 651807), "Safari Zone: Riolu", "RIOLU", "SAFARI_ZONE_"))
  add(caughtIn("g4o_safari_gible", both(nil, 651806), "Safari Zone: Gible", "GIBLE", "SAFARI_ZONE_"))
  add(caughtIn("g4o_safari_bagon", both(nil, 651805), "Safari Zone: Bagon", "BAGON", "SAFARI_ZONE_"))
  add(L.onEvent("g4o_lapras", both(nil, 648041), "Lapras in Union Cave", "battle.started", function(ev, f, ctx)
    return type(ev) == "table" and tostring(ev.species or ""):upper() == "LAPRAS"
      and tostring(ctx.map or ""):sub(1, 10) == "UNION_CAVE"
  end, { category = "POKEMON" }))

  -- ------------------ more people
  -- The rival's battles, by map: the first in Cherrygrove City (also behind
  -- you once the Zephyr Badge is in), the one at Indigo Plateau later on.
  local function rivalAt(prefix, when)
    return function(ev, f, ctx)
      local b = ctx.battle
      return b ~= nil and ev and ev.result == "win" and tostring(b.trainerId or ""):match("^TRAINER_RIVAL_") ~= nil
        and tostring(ctx.map or ""):sub(1, #prefix) == prefix and (when == nil or when())
    end
  end
  local function weekday(...)
    local days = {}
    for _, d in ipairs({ ... }) do days[d] = true end
    return function() return days[os.date("*t").wday] == true end -- 1 is Sunday
  end
  local cherrygrove = L.onEvent("g4o_rival1", both(nil, 626572), "The red-haired boy", "battle.ended",
    rivalAt("CHERRYGROVE"), { category = "STORY" })
  cherrygrove.check = function(f) return f.badge(0) end
  add(cherrygrove)
  add(L.onEvent("g4o_rival_indigo", both(125797), "The rival at Indigo Plateau", "battle.ended",
    rivalAt("INDIGO_PLATEAU"), { category = "BATTLE" }))
  add(L.onEvent("g4o_rival_indigo_ss", both(nil, 648187), "The rival at Indigo Plateau", "battle.ended",
    rivalAt("INDIGO_PLATEAU", weekday(2, 4)), { category = "BATTLE", note = "On a Monday or Wednesday." }))
  add(L.anyFlag("g4o_kanto_starter", both(nil, 648044), "A Kanto starter from Oak", {
    "FLAG_HIDE_OAKS_LAB_BULBASAUR_BALL", "FLAG_HIDE_OAKS_LAB_SQUIRTLE_BALL", "FLAG_HIDE_OAKS_LAB_CHARMANDER_BALL",
  }, { category = "GIFTS", fidelity = "interpretation", note = "Counts once a Poké Ball in Oak's lab is gone." }))
  local HMS = { "CUT", "FLY", "SURF", "STRENGTH", "WHIRLPOOL", "ROCK_SMASH", "WATERFALL", "ROCK_CLIMB" }
  add(L.state("g4o_smeargle", both(122572), "Smeargle with four HM moves", function(f)
    local hm = {}
    for _, name in ipairs(HMS) do if f.data().moves[name] then hm[f.data().moves[name]] = true end end
    return f.anyMon(function(species, m)
      if species ~= "SMEARGLE" or type(m.moves) ~= "table" then return false end
      local seen, n = {}, 0
      for _, mv in pairs(m.moves) do
        mv = tonumber(type(mv) == "table" and (mv.id or mv.move) or mv)
        if mv and hm[mv] and not seen[mv] then seen[mv] = true; n = n + 1 end
      end
      return n >= 4
    end)
  end, { category = "POKEMON" }))
  add(L.flag("g4o_haircut", both(125277, 637028), "A new haircut", "FLAG_DAILY_GOT_HAIRCUT", { category = "SIDE" }))
  add(L.hasItem("g4o_hm06", both(nil, 651803), "HM06 Rock Smash", "HM06", { category = "ITEMS" }))
  add(L.hasItem("g4o_tm27", both(nil, 636812), "TM27 Return", "TM27", { category = "ITEMS" }))
  add(L.hasItem("g4o_tm64", both(nil, 636815), "TM64 Explosion", "TM64", { category = "ITEMS" }))

  -- ------------------ collections (the adventure's own records,
  -- src/core/game4/Profile.lua)
  local function tbl(v) return type(v) == "table" and v or {} end
  local function counted(id, ra, title, goal, unit, count, extra)
    return L.state(id, ra, title, function(f)
      local n = count(f.player() or {}, f)
      if n >= goal then return true end
      return n
    end, with({ category = "SIDE", goal = goal, unit = unit }, extra))
  end
  add(counted("g4o_seals", both(125709, 637186), "Every Seal", 77, "SEALS", function(p)
    local n = 0
    for _, c in pairs(tbl(tbl(p.seals).owned)) do if (tonumber(c) or 0) > 0 then n = n + 1 end end
    return n
  end, { fidelity = "interpretation", note = "Counts 77 kinds of Seal in the Seal Case." }))
  add(L.state("g4o_capsule", both(125708), "Eight Seals on a Ball Capsule", function(f)
    for _, cap in pairs(tbl(tbl((f.player() or {}).seals).capsules)) do
      if type(cap) == "table" and #cap >= 8 then return true end
    end
    return false
  end, { category = "SIDE" }))
  add(counted("g4o_berries", both(125706, 648477), "Every Berry", 43, "ITEMS", function(p, f)
    local n = 0
    for id = 149, 212 do if f.hasItem(id) then n = n + 1 end end
    return n
  end, { category = "ITEMS", fidelity = "interpretation", note = "Counts 43 kinds of Berry in the Bag at once." }))
  add(counted("g4o_wallpapers", both(125691), "Primo's wallpapers", 8, "ITEMS", function(p)
    local n = 0
    for _, on in pairs(tbl(p.wallpapers)) do if on then n = n + 1 end end
    return n
  end, { note = "Counts the eight wallpapers the passwords unlock." }))
  add(counted("g4o_photos", both(119492), "A full Photo Album", 36, "PHOTOS", function(p)
    local maps, n = {}, 0
    for _, ph in ipairs(tbl(p.photos)) do
      local m = type(ph) == "table" and ph.map
      if m and not maps[m] then maps[m] = true; n = n + 1 end
    end
    return n
  end, { note = "Counts photos of 36 different places." }))
  add(L.state("g4o_mom_package", both(124160), "A package from Mom", function(f)
    local mom = tbl(tbl((f.player() or {}).phone).mom)
    for _, got in pairs(tbl(mom.given)) do if got then return true end end
    return false
  end, { category = "SIDE" }))
  -- SoulSilver's photos with the Leaders. The photo spots (a/2/5/4) each put
  -- one person in the picture by their sprite, and a Leader is only there on
  -- their days, so the map and the sprite are enough.
  local function photoWith(f, mapName, sprite, state)
    local want
    for n, nm in pairs(f.data().maps or {}) do if nm == mapName then want = n end end
    for _, ph in ipairs(tbl((f.player() or {}).photos)) do
      if type(ph) == "table" and ph.map == want and (sprite == nil or ph.subject == sprite)
        and (state == nil or ph.state == state) then return true end
    end
    return false
  end
  local PHOTOS = {
    { 637007, "Photo: Bugsy", "NATIONAL_PARK", 353 },
    { 637008, "Photo: the Day-Care Man", "ROUTE_34", 330 },
    { 637009, "Photo: the Dragon Master", "DRAGONS_DEN_SHRINE", 387 },
    { 637010, "Photo: Falkner", "CELADON_DEPARTMENT_STORE_4F", 352 },
    { 637011, "Photo: Whitney", "GOLDENROD_DEPARTMENT_STORE_6F", 354 },
    { 637012, "Photo: Morty", "BELLCHIME_TOWER", 355 },
    { 637013, "Photo: Pryce", "MAHOGANY_GYM_LEADER_ROOM", 358 },
    { 637014, "Photo: Janine", "ROUTE_22_POKEMON_LEAGUE_RECEPTION_GATE", 372 },
    { 637015, "Photo: Lt. Surge", "ROUTE_39", 368 },
    { 637016, "Photo: Erika", "CELADON", 371 },
    { 637017, "Photo: Clair", "DRAGONS_DEN", 359 },
    { 637018, "Photo: Misty", "ROUTE_25", 370 },
    { 637019, "Photo: Blaine", "CINNABAR_ISLAND", 374 },
    { 637020, "Photo: Brock", "DIGLETT_CAVE", 373 },
    { 637021, "Photo: Sabrina", "SS_AQUA_OLIVINE_PORT_EXTERIOR", 369 },
    { 637022, "Photo: Jasmine", "OLIVINE_CAFE", 357 },
    { 637023, "Photo: Chuck", "ROUTE_47", 356 },
    { 637024, "Photo: Blue", "CINNABAR_ISLAND", 375 },
  }
  for i, ph in ipairs(PHOTOS) do
    add(L.state("g4o_photo" .. i, both(nil, ph[1]), ph[2], function(f)
      return photoWith(f, ph[3], ph[4])
    end, { category = "PHOTOS" }))
  end
  -- state 3 is the Team Rocket uniform (src/core/game4/PhotoAlbum.lua)
  add(L.state("g4o_photo_rocket", both(nil, 637026), "Photo: undercover", function(f)
    return photoWith(f, "GOLDENROD_TUNNEL_B1F", nil, 3)
  end, { category = "PHOTOS" }))

  local function contacts(list)
    return function(p)
      local n = 0
      for _, id in ipairs(list) do if tbl(p.contacts)[tostring(id)] then n = n + 1 end end
      return n
    end
  end
  -- pret's PHONE_CONTACT_* numbers
  add(counted("g4o_numbers_johto", both(nil, 636214), "Every Johto Leader's number", 8, "CONTACTS",
    contacts({ 18, 34, 17, 37, 32, 38, 39, 27 })))
  add(counted("g4o_numbers_kanto", both(nil, 636235), "Every Kanto Leader's number", 8, "CONTACTS",
    contacts({ 33, 29, 36, 28, 26, 35, 30, 31 })))

  -- ------------------ areas
  -- The maps come from pret's names; "VIOLET" also takes every map named
  -- VIOLET_*. These are this mod's reading of each area.
  local ITEMS = { items = true, hidden = true }
  local AREA_ITEMS = {
    { 633585, { "NEW_BARK", "ROUTE_29", "CHERRYGROVE", "ROUTE_30" } },
    { 633586, { "ROUTE_31", "VIOLET", "SPROUT_TOWER" } },
    { 633587, { "ROUTE_32", "RUINS_OF_ALPH", "UNION_CAVE" } },
    { 633588, { "AZALEA", "SLOWPOKE_WELL", "ILEX_FOREST", "ROUTE_34" } },
    { 633589, { "GOLDENROD" } },
    { 633590, { "ROUTE_35", "ROUTE_36", "POKEATHLON_DOME", "NATIONAL_PARK" } },
    { 633591, { "ECRUTEAK", "BURNED_TOWER", "ROUTE_38", "ROUTE_39" } },
    { 633592, { "BELLCHIME_TOWER", "BELL_TOWER" } },
    { 633593, { "OLIVINE", "ROUTE_40", "BATTLE_FRONTIER_FRONTIER_ACCESS", "FRONTIER_ACCESS" } },
    { 633594, { "CIANWOOD", "CLIFF_EDGE_GATE", "CLIFF_CAVE", "ROUTE_47", "ROUTE_48", "SAFARI_ZONE" } },
    { 633595, { "MOUNT_MORTAR" } },
    { 633596, { "ROUTE_42", "ROUTE_43", "LAKE_OF_RAGE", "MAHOGANY" } },
    { 633597, { "TEAM_ROCKET_HEADQUARTERS" } },
    { 633598, { "ROUTE_44", "ICE_PATH" } },
    { 633599, { "DRAGONS_DEN", "ROUTE_45" } },
    { 633600, { "DARK_CAVE", "ROUTE_46" } },
    { 633601, { "ROUTE_27", "TOHJO_FALLS", "ROUTE_26" } },
    { 633602, { "VICTORY_ROAD", "INDIGO_PLATEAU" } },
    { 633603, { "ROUTE_41", "WHIRL_ISLANDS" } },
    { 633604, { "VERMILION", "ROUTE_11", "ROUTE_6" } },
    { 633605, { "ROUTE_5", "ROUTE_7", "ROUTE_8" } },
    { 633606, { "ROCK_TUNNEL", "ROUTE_9", "ROUTE_10" } },
    { 633607, { "CERULEAN", "ROUTE_24", "ROUTE_25" } },
    { 633608, { "CELADON", "ROUTE_17", "FUCHSIA" } },
    { 633609, { "DIGLETT_CAVE", "ROUTE_12", "ROUTE_13", "ROUTE_14", "ROUTE_15" } },
    { 633610, { "PEWTER", "ROUTE_3", "ROUTE_4", "MOUNT_MOON" } },
    { 633611, { "VIRIDIAN", "ROUTE_2" } },
    { 633612, { "CINNABAR_ISLAND", "ROUTE_19", "ROUTE_20", "ROUTE_21" } },
    { 633613, { "SEAFOAM_ISLANDS" } },
    { 633614, { "MOUNT_SILVER", "ROUTE_28" } },
    { 633615, { "CERULEAN_CAVE" } },
  }
  for i, a in ipairs(AREA_ITEMS) do
    add(L.area4("g4o_items" .. i, both(nil, a[1]), "Items: " .. a[2][1]:lower():gsub("_", " "), a[2], ITEMS))
  end
  local TRAINERS = { trainers = true }
  local AREA_TRAINERS = {
    { 633568, { "ROUTE_30", "ROUTE_31", "SPROUT_TOWER" } },
    { 633569, { "ROUTE_32", "ROUTE_33", "RUINS_OF_ALPH", "UNION_CAVE" } },
    { 633570, { "ROUTE_34", "ROUTE_35", "GOLDENROD_TUNNEL" } },
    { 633571, { "NATIONAL_PARK", "ROUTE_36", "ROUTE_37", "BURNED_TOWER" } },
    { 633572, { "ROUTE_38", "ROUTE_39", "OLIVINE", "OLIVINE_LIGHTHOUSE" } },
    { 633573, { "ROUTE_40", "ROUTE_41", "ROUTE_47" } },
    { 633574, { "ROUTE_42", "ROUTE_43", "MOUNT_MORTAR", "LAKE_OF_RAGE" } },
    { 633575, { "DRAGONS_DEN", "ROUTE_44", "ROUTE_45", "ROUTE_46" } },
    { 633576, { "ROUTE_27", "ROUTE_26" } },
    { 633577, { "SS_AQUA" } },
    { 633578, { "ROUTE_6", "ROUTE_11", "ROUTE_12" } },
    { 633579, { "ROUTE_8", "ROUTE_9", "ROUTE_10" } },
    { 633580, { "ROUTE_24", "ROUTE_25", "ROUTE_3", "ROUTE_4" } },
    { 633581, { "ROUTE_17", "ROUTE_18" } },
    { 633582, { "ROUTE_13", "ROUTE_14", "ROUTE_15" } },
    { 633583, { "ROUTE_1", "ROUTE_2", "VIRIDIAN_FOREST" } },
    { 633584, { "ROUTE_19", "ROUTE_20", "ROUTE_21", "SEAFOAM_ISLANDS" } },
  }
  for i, a in ipairs(AREA_TRAINERS) do
    add(L.area4("g4o_trainers" .. i, both(nil, a[1]), "Trainers: " .. a[2][1]:lower():gsub("_", " "), a[2], TRAINERS))
  end
  -- HeartGold's region-wide sweeps. Routes 26 to 28, Tohjo Falls, Victory
  -- Road, Indigo Plateau and Mt. Silver count as Kanto here.
  local KANTO_MAPS = {
    "PALLET", "VIRIDIAN", "PEWTER", "CERULEAN", "LAVENDER", "VERMILION", "CELADON", "FUCHSIA",
    "CINNABAR_ISLAND", "INDIGO_PLATEAU", "SAFFRON", "DIGLETT_CAVE", "MOUNT_MOON", "ROCK_TUNNEL",
    "CERULEAN_CAVE", "SEAFOAM_ISLANDS", "VIRIDIAN_FOREST", "VICTORY_ROAD", "TOHJO_FALLS", "MOUNT_SILVER",
    "ROUTE_1", "ROUTE_2", "ROUTE_3", "ROUTE_4", "ROUTE_5", "ROUTE_6", "ROUTE_7", "ROUTE_8", "ROUTE_9",
    "ROUTE_10", "ROUTE_11", "ROUTE_12", "ROUTE_13", "ROUTE_14", "ROUTE_15", "ROUTE_16", "ROUTE_17",
    "ROUTE_18", "ROUTE_19", "ROUTE_20", "ROUTE_21", "ROUTE_22", "ROUTE_24", "ROUTE_25", "ROUTE_26",
    "ROUTE_27", "ROUTE_28", "SS_AQUA_VERMILION",
  }
  local JOHTO_MAPS = {
    "NEW_BARK", "CHERRYGROVE", "VIOLET", "AZALEA", "GOLDENROD", "ECRUTEAK", "OLIVINE", "CIANWOOD",
    "MAHOGANY", "BLACKTHORN", "LAKE_OF_RAGE", "NATIONAL_PARK", "SPROUT_TOWER", "BELL_TOWER",
    "BELLCHIME_TOWER", "BURNED_TOWER", "RUINS_OF_ALPH", "UNION_CAVE", "SLOWPOKE_WELL", "ILEX_FOREST",
    "MOUNT_MORTAR", "ICE_PATH", "WHIRL_ISLANDS", "DARK_CAVE", "DRAGONS_DEN", "CLIFF_CAVE",
    "CLIFF_EDGE_GATE", "TEAM_ROCKET_HEADQUARTERS", "SS_AQUA_1F", "SS_AQUA_B1F", "SS_AQUA_CAPTAIN_ROOM",
    "SS_AQUA_OLIVINE", "ROUTE_29", "ROUTE_30", "ROUTE_31", "ROUTE_32", "ROUTE_33", "ROUTE_34",
    "ROUTE_35", "ROUTE_36", "ROUTE_37", "ROUTE_38", "ROUTE_39", "ROUTE_40", "ROUTE_41", "ROUTE_42",
    "ROUTE_43", "ROUTE_44", "ROUTE_45", "ROUTE_46", "ROUTE_47", "ROUTE_48",
  }
  add(L.area4("g4o_johto_hidden", both(122604), "Hidden items: Johto", JOHTO_MAPS, { hidden = true }))
  add(L.area4("g4o_kanto_hidden", both(122619), "Hidden items: Kanto", KANTO_MAPS, { hidden = true }))
  add(L.area4("g4o_johto_items", both(122634), "Items: Johto", JOHTO_MAPS, { items = true }))
  add(L.area4("g4o_kanto_items", both(122635), "Items: Kanto", KANTO_MAPS, { items = true }))
  add(L.area4("g4o_johto_trainers", both(123232), "Trainers: Johto", JOHTO_MAPS, TRAINERS))
  add(L.area4("g4o_kanto_trainers", both(123235), "Trainers: Kanto", KANTO_MAPS, TRAINERS))

  return out
end

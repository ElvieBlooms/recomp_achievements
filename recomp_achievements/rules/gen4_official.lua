-- rules/gen4_official.lua
-- Detectors for the RetroAchievements lists of HeartGold (125) and SoulSilver
-- (236). RA lists the two games apart, so one rule often links both ids.
-- Titles are the mod's own short names; with the RA catalogs installed the
-- menu shows RA's text instead. Most entries read pret flags, badges, the
-- Pokédex and the bag from the live adventure (adapters/gen4.lua).
-- ------------------

return function(L)
  local out = {}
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

  return out
end

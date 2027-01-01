-- main.lua
-- Entry point for Recomp Achievements. Gen1Recomp runs this file in the mod
-- sandbox and passes in `mod`, the API 3 object (src/mods/Loader.lua:_api).
-- Everything is wired here, top to bottom, so it doubles as a map of the mod:
--
--   core/util.lua      small helpers (copy, clamp, string checks)
--   core/ledger.lua    the save bucket: what's unlocked or in progress
--   core/registry.lua  achievement definitions known this session
--   core/engine.lua    the one award path every unlock goes through
--   core/api.lua       the public exports other mods call
--   adapters/gen*.lua  read each generation's save into plain "facts"
--   rules/gen*.lua     our own detectors, checked by this mod, not RA
--   catalog/*.lua      optional RA reference text (developer import)
--   ui/text.lua        font-safe text and status marks
--   ui/toast.lua       unlock popups, drawn on the render.hud hook
--   ui/browser.lua     the ACHIEVEMENTS screen opened from START
--   ui/second.lua      the same menu on a second display, by touch
--
-- Definitions are rebuilt from code each session; records live in the save.
-- Nothing saved is ever a function, so a save still loads without this mod.
-- ------------------

return function(mod)
  -- ------------------ import
  -- Loads one of our own files. require("mods.<id>.file") would go through
  -- the engine's global require; mod:read plus load keeps the file in our
  -- sandbox and works whatever folder name the mod is installed under.
  -- Results are cached like require.
  local cache = {}
  local function import(path)
    if cache[path] ~= nil then return cache[path] end
    local source = mod:read(path)
    assert(source, "recomp_achievements: missing file " .. path)
    local chunk, err = load(source, "@" .. mod.id .. "/" .. path)
    assert(chunk, err)
    local result = chunk()
    cache[path] = result == nil and true or result
    return result
  end

  local util     = import("core/util.lua")
  local Ledger   = import("core/ledger.lua")
  local Registry = import("core/registry.lua")
  local Engine   = import("core/engine.lua")
  local Api      = import("core/api.lua")
  local Text     = import("ui/text.lua")
  local Toast    = import("ui/toast.lua")
  local Browser  = import("ui/browser.lua")
  local Chime    = import("ui/chime.lua")
  local Modern   = import("ui/modern.lua")
  local Native3  = import("ui/native3.lua")
  local Share    = import("ui/share.lua")

  -- ------------------ options
  -- These live in mod.options, shared across saves, because they're
  -- preferences, not progress.
  mod.options:define({
    -- Opens the menu from the Mods manager. The options screen has no
    -- buttons, so this is a one-choice row; any press fires
    -- mod.options_changed (see Browser.install).
    { key = "openMenu", type = "choice", label = "OPEN TROPHIES", default = "go",
      choices = { { "PRESS A", "go" } } },
    -- Turn off when another mod replaces the START menu.
    { key = "startMenuEntry", type = "toggle", label = "START MENU ENTRY", default = true },
    { key = "toasts", type = "toggle", label = "UNLOCK POPUPS", default = true },
    { key = "popupStyle", type = "choice", label = "POPUP STYLE", default = "modern",
      choices = { { "MODERN", "modern" }, { "CORNER", "corner" }, { "CLASSIC GB", "classic" } } },
    { key = "progressPopups", type = "toggle", label = "PROGRESS POPUPS", default = true },
    -- pinned achievements at the top right (START on one in the menu)
    { key = "tracker", type = "choice", label = "PINNED TRACKER", default = "on",
      choices = { { "ON", "on" }, { "OFF", "off" } } },
    -- the menu on a second display (ui/second.lua); with Kanto Gear it's an
    -- app there instead
    { key = "secondScreen", type = "choice", label = "SECOND SCREEN", default = "off",
      choices = { { "OFF", "off" }, { "ON", "on" } } },
    -- RetroAchievements' wording only: no allowances for rematch mods (see
    -- ctx.strict in core/engine.lua)
    { key = "raMode", type = "choice", label = "RA MODE", default = "off",
      choices = { { "OFF", "off" }, { "ON", "on" } } },
    { key = "unlockSound", type = "toggle", label = "UNLOCK SOUND", default = true },
    { key = "extras", type = "toggle", label = "BONUS ACHIEVEMENTS", default = true },
    { key = "showHidden", type = "toggle", label = "REVEAL HIDDEN", default = false },
    { key = "showReference", type = "toggle", label = "SHOW RA REFERENCE", default = false },
    { key = "menuTheme", type = "choice", label = "THEME", default = "gameboy",
      choices = { { "GAME BOY", "gameboy" }, { "GRUVBOX DARK", "gruvbox_dark" },
                  { "GRUVBOX LIGHT", "gruvbox_light" }, { "NORD", "nord" }, { "MIDNIGHT", "midnight" } } },
    { key = "menuSize", type = "choice", label = "MENU SIZE", default = "full",
      choices = { { "FULL SCREEN", "full" }, { "GAME AREA", "game" } } },
    -- PIXEL for screens that shrink the picture to fit (ui/modern.lua, text)
    { key = "menuFont", type = "choice", label = "MENU FONT", default = "auto",
      choices = { { "AUTO", "auto" }, { "SMOOTH", "smooth" }, { "PIXEL", "pixel" } } },
    { key = "classicMenu", type = "toggle", label = "CLASSIC MENU", default = false },
    { key = "debug", type = "toggle", label = "DEBUG LOG", default = false },
  })

  local ledger = Ledger.new(mod, util)
  local registry = Registry.new(util)
  local toast = Toast.new(mod, util, Text, Chime.new(mod))
  toast.Modern = Modern
  local engine = Engine.new({
    mod = mod, util = util, ledger = ledger, registry = registry, toast = toast,
  })
  -- RA MODE: rules refuse their allowances beyond RA's wording
  engine.strict = function() return mod.options:get("raMode") == "on" end
  toast.gameOf = function() return engine.game end -- popup accent colour
  -- the pinned tracker, when a save is loaded
  toast.pinnedRows = function() return engine.active and engine:pinnedRows() or {} end
  -- the tracker keeps off Galar Rising's raid, which fills the window
  toast.busy = function()
    local other = mod.find and mod.find("max_raids")
    local raid = other and type(other.exports) == "table" and other.exports.raid
    if type(raid) ~= "table" or type(raid.active) ~= "function" then return false end
    local ok, on = pcall(raid.active)
    return ok and on == true
  end

  -- ------------------ built-in content
  -- Each generation gets an adapter (save to facts), its RA-list rules,
  -- its bonus rules and the optional RA catalogs.
  -- rules/common.lua applies to every generation.
  local function addRules(list, extra)
    for _, rule in ipairs(list) do
      if extra then rule.extra = true end
      engine:addRule(rule)
    end
  end
  local function loadCatalogs(games)
    -- Catalogs come from tools/fetch_ra_catalog.py and are optional,
    -- so a missing file is normal.
    for _, game in ipairs(games) do
      if mod:info("catalog/" .. game .. ".lua") then
        local ok, catalog = pcall(import, "catalog/" .. game .. ".lua")
        if ok and type(catalog) == "table" then
          registry:addCatalog(game, catalog)
        else
          mod.log:warn("catalog/%s.lua failed to load: %s", game, tostring(catalog))
        end
      end
    end
  end

  local supported = true
  if mod.generation == 1 then
    engine:setAdapter(import("adapters/gen1.lua").new(mod, util))
    -- RA-linked rules first (they show RA's text when the catalog is
    -- installed), then this mod's own bonus achievements.
    addRules(import("rules/gen1_official.lua")(import("rules/gen1_lib.lua")))
    addRules(import("rules/gen1.lua"), true)
    loadCatalogs({ "red", "blue", "yellow" })
  elseif mod.generation == 2 then
    engine:setAdapter(import("adapters/gen2.lua").new(mod, util, function(v) return import("data/gen2_" .. v .. ".lua") end))
    if mod:info("rules/gen2_official.lua") then
      addRules(import("rules/gen2_official.lua")(import("rules/gen2_lib.lua")))
    end
    addRules(import("rules/gen2.lua"), true)
    loadCatalogs({ "gold", "silver", "crystal" })
  elseif mod.generation == 3 then
    -- FireRed, LeafGreen, Emerald, Ruby and Sapphire.
    engine:setAdapter(import("adapters/gen3.lua").new(mod, util, function(f) return import("data/gen3_" .. f .. ".lua") end))
    if mod:info("rules/gen3_official.lua") then
      addRules(import("rules/gen3_official.lua")(import("rules/gen3_lib.lua")))
    end
    if mod:info("rules/gen3_emerald.lua") then
      addRules(import("rules/gen3_emerald.lua")(import("rules/gen3_lib.lua")))
    end
    if mod:info("rules/gen3_rs.lua") then
      addRules(import("rules/gen3_rs.lua")(import("rules/gen3_lib.lua")))
    end
    if mod:info("rules/gen3.lua") then addRules(import("rules/gen3.lua"), true) end
    loadCatalogs({ "firered", "leafgreen", "emerald", "ruby", "sapphire" })
  elseif mod.generation == 4 then
    -- HeartGold and SoulSilver.
    engine:setAdapter(import("adapters/gen4.lua").new(mod, util, function() return import("data/gen4_hgss.lua") end))
    if mod:info("rules/gen4_official.lua") then
      local L = import("rules/gen4_lib.lua")(import("rules/gen3_lib.lua"))
      addRules(import("rules/gen4_official.lua")(L))
    end
    loadCatalogs({ "heartgold", "soulsilver" })
  elseif mod.generation == 5 then
    -- Black and White.
    engine:setAdapter(import("adapters/gen5.lua").new(mod, util, function() return import("data/gen5_bw.lua") end))
    if mod:info("rules/gen5_official.lua") then
      addRules(import("rules/gen5_official.lua")(import("rules/gen3_lib.lua")))
    end
    loadCatalogs({ "black", "white" })
  else
    supported = false
    mod.log:info("this generation isn't supported yet; achievements stay off")
  end
  if supported then
    addRules(import("rules/common.lua"), true)
    if mod:info("catalog/links.lua") then
      local ok, links = pcall(import, "catalog/links.lua")
      if ok and type(links) == "table" then registry:addLinks(links) end
    end
  end

  -- ------------------ public API
  -- Whatever is in mod.exports when this returns is what other mods get
  -- from mod.find("recomp_achievements").exports.
  local SignIn = import("ui/signin.lua")
  SignIn.install(mod, engine, Modern)
  Api.install(mod, engine, util, Share, Modern, SignIn)

  -- ------------------ engine events
  -- Save, battle and frame hooks; core/engine.lua explains each one.
  engine:wire()

  -- ------------------ UI
  -- The START menu row, the achievements screen and the popups.
  Browser.install(mod, engine, util, Text, Share, Modern, Native3)
  -- the menu on a second display, when there is one
  local Second = import("ui/second.lua")
  local second = Second.install({ mod = mod, engine = engine, Browser = Browser, Modern = Modern,
                                  ScreenShare = import("ui/screenshare.lua"), titles = Modern.GAME_NAMES })
  Browser.onOpen = function() second:show() end
  -- for mods that share the second screen (NaviPlay steps aside for Galar
  -- Rising's function of the same name): true while our menu is on it.
  -- Mods carrying ui/screenshare.lua use exports.secondScreen instead.
  mod.exports.secondScreenShown = function() return second:up() == true and second.share.front == true end
  mod.events:on("mod.options_changed", function(ev)
    if type(ev) == "table" and ev.mod == mod.id and ev.key == "secondScreen" then second:show() end
  end)
  toast:install()
end

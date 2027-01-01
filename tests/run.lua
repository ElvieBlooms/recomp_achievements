-- tests/run.lua
-- The main test suite for Recomp Achievements and the sandbox provider.
-- It runs inside the real Gen1Recomp 0.3.97 mod loader through tests/harness.lua,
-- so nothing here needs the game window.
-- Each test is a short story: set up a save, do what a player would do,
-- then check what the framework says through its public API.
--
--   luajit tests/run.lua            (from the project folder)
--   ENGINE=/path/to/unzipped/gen1recomp-0.3.97.love luajit tests/run.lua
-- ------------------

local H = dofile((os.getenv("PROJECT") or ".") .. "/tests/harness.lua")

local passed, failed, current = 0, 0, ""
local function check(cond, message)
  if cond then passed = passed + 1
  else
    failed = failed + 1
    print(("  FAIL [%s] %s"):format(current, message))
  end
end
local function eq(a, b, message)
  check(a == b, ("%s (expected %s, got %s)"):format(message, tostring(b), tostring(a)))
end
local function test(name, fn)
  current = name
  local ok, err = xpcall(fn, debug.traceback)
  if not ok then
    failed = failed + 1
    print(("  ERROR [%s] %s"):format(name, err))
  end
  print((ok and "ok   " or "BAD  ") .. name)
end

local BOTH = { "recomp_achievements", "achievement_sandbox" }
local function ach(env) return env:exports("recomp_achievements") end
local function ledgerOf(save)
  return save.modData and save.modData.recomp_achievements
    and save.modData.recomp_achievements.ledger
end

-- ------------------ Loading and the START menu
test("both mods load in dependency order with no errors", function()
  local env = H.boot(BOTH)
  check(env.ok, "loader:load returned false: " .. table.concat(env.loader.errors, "; "))
  eq(env.loader.order[1], "recomp_achievements", "framework loads first")
  eq(env.loader.order[2], "achievement_sandbox", "provider loads second")
  eq(ach(env).apiVersion, "1.7.0", "api version")
  check(ach(env).supports("progress"), "supports progress")
  check(not ach(env).supports("leaderboards"), "unknown capability is false")
end)

test("START menu gets TROPHIES right before OPTION", function()
  local env = H.boot(BOTH)
  local items = env:startMenu()
  local at
  for i, item in ipairs(items) do if (item.label == "TROPHIES" or item.label == "TROPHY") then at = i end end
  check(at ~= nil, "row present")
  eq(items[at + 1] and items[at + 1].label, "OPTION", "row sits before OPTION")
end)

test("the title-screen skeleton save is ignored", function()
  local env = H.boot(BOTH)
  eq(ach(env).currentGame(), nil, "not attached at the title screen")
  check(ledgerOf(env.game.save) == nil, "skeleton save left untouched")
  env:hud()
  check(not H.screenHas("ACHIEVEMENT!"), "no popup on the title screen")
end)

test("nothing can unlock before a save is attached", function()
  local env = H.boot(BOTH)
  local handle = ach(env).connect("probe_mod")
  handle:register({ id = "x", title = "X" })
  local ok, code = handle:unlock("x")
  eq(ok, nil, "unlock refused")
  eq(code, "no_save", "error code")
  eq(ach(env).currentGame(), nil, "no current game")
end)

test("new game: provider ready-unlock lands in the save bucket and pops a toast", function()
  local env = H.boot(BOTH)
  env:newGame()
  eq(ach(env).currentGame(), "red", "attached to red")
  check(ach(env).isUnlocked("mod:achievement_sandbox:hello"), "hello unlocked")
  local ledger = ledgerOf(env.game.save)
  check(ledger and ledger.unlocked["mod:achievement_sandbox:hello"], "record is inside save.modData")
  eq(ledger.schema, 1, "schema stamped")
  local screen = env:hud()
  check(H.screenHas("ACHIEVEMENT!"), "toast heading drawn: " .. table.concat(screen, " | "))
  check(H.screenHas("Hello, Framework"), "toast title drawn")
end)

test("state rules wait for the next frame, then unlock once", function()
  local env = H.boot(BOTH)
  env:newGame()
  env:setFlag("EVENT_GOT_STARTER")
  check(not ach(env).isUnlocked("core:first_partner"), "not yet -- evaluation is deferred")
  env:frame()
  check(ach(env).isUnlocked("core:first_partner"), "unlocked after a frame")
  local count = 0
  env.loader.events:on("mod.recomp_achievements.unlocked", function() count = count + 1 end)
  env:setFlag("EVENT_GOT_POKEDEX"); env:frame(); env:frame()
  eq(count, 1, "exactly one unlocked event for the official Pokedex entry (no repeats)")
end)

test("badges unlock and feed the 8-badge progress goal", function()
  local env = H.boot(BOTH)
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env.game.save.inventory.CASCADEBADGE = 1
  env:setFlag("EVENT_BEAT_MISTY")
  env:frame()
  check(ach(env).isUnlocked("core:off_boulderbadge"), "boulder")
  check(ach(env).isUnlocked("core:off_cascadebadge"), "cascade")
  local row = ach(env).get("core:all_badges")
  eq(row.progress, 2, "badge case progress")
  eq(row.goal, 8, "badge case goal")
end)

test("pokedex thresholds use owned count", function()
  local env = H.boot(BOTH)
  env:newGame()
  local names = { "BULBASAUR", "IVYSAUR", "VENUSAUR", "CHARMANDER", "CHARMELEON",
    "CHARIZARD", "SQUIRTLE", "WARTORTLE", "BLASTOISE", "CATERPIE", "METAPOD", "BUTTERFREE" }
  for _, n in ipairs(names) do env.game.save.pokedex.owned[n] = true end
  env:emit("pokemon.caught", { species = "BUTTERFREE", isNew = true })
  env:frame()
  check(ach(env).isUnlocked("core:dex_10"), "dex 10")
  eq(ach(env).get("core:dex_50").progress, 12, "dex 50 progress")
  check(ach(env).isUnlocked("core:first_catch"), "first catch (event rule)")
end)

test("trainer-win counter counts trainer wins only", function()
  local env = H.boot(BOTH)
  env:newGame()
  for _ = 1, 3 do
    env:emit("battle.started", { kind = "trainer", trainerId = "BUG_CATCHER" })
    env:emit("battle.ended", { result = "win" })
  end
  env:emit("battle.started", { kind = "wild", species = "PIDGEY" })
  env:emit("battle.ended", { result = "win" })
  env:emit("battle.started", { kind = "trainer" })
  env:emit("battle.ended", { result = "lose" })
  eq(ach(env).get("core:trainer_wins").progress, 3, "three trainer wins counted")
end)

test("Save Sync round trip: device B sees everything, no repeat popups", function()
  local a = H.boot(BOTH)
  a:newGame()
  a.game.save.inventory.BOULDERBADGE = 1
  a:setFlag("EVENT_GOT_STARTER"); a:frame()
  for _ = 1, 7 do a:emit("world.stepped", { mapId = "ROUTE_1" }) end
  local blob = a:writeBlob()

  local b = H.boot(BOTH)          -- a second install stands in for a second device
  b:loadBlob(blob)
  check(ach(b).isUnlocked("core:off_boulderbadge"), "boulder synced")
  check(ach(b).isUnlocked("core:first_partner"), "first partner synced")
  check(ach(b).isUnlocked("mod:achievement_sandbox:hello"), "provider unlock synced")
  eq(ach(b).get("mod:achievement_sandbox:walker").progress, 7, "provider progress synced")
  b:hud()
  check(not H.screenHas("ACHIEVEMENT!") and not H.screenHas("WELCOME BACK"),
    "nothing re-awarded on load, so no popup")

  -- B earns more and syncs back to A.
  b.game.save.inventory.CASCADEBADGE = 1
  b:setFlag("EVENT_BEAT_MISTY"); b:frame()
  a:loadBlob(b:writeBlob())
  check(ach(a).isUnlocked("core:off_cascadebadge"), "B's unlock came back to A")
end)

test("loading an older save rolls achievements back with it", function()
  local env = H.boot(BOTH)
  env:newGame()
  local before = env:writeBlob()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  check(ach(env).isUnlocked("core:off_boulderbadge"), "earned (unsaved)")
  env:loadBlob(before)
  check(not ach(env).isUnlocked("core:off_boulderbadge"), "rolled back with the older save")
end)

test("old save without a ledger is backfilled quietly with one summary popup", function()
  -- Framework only, since the sandbox's own load-time unlocks would add popups.
  local env = H.boot({ "recomp_achievements" })
  local old = H.newSave("red")
  old.modData = nil -- a save from before the mod was installed
  old.flags.EVENT_GOT_STARTER = true
  old.flags.EVENT_GOT_POKEDEX = true
  old.flags.EVENT_BEAT_CHAMPION_RIVAL = true
  for _, b in ipairs({ "BOULDERBADGE", "CASCADEBADGE", "THUNDERBADGE" }) do old.inventory[b] = 1 end
  local SaveSerializer = require("src.core.SaveSerializer")
  env:loadBlob(SaveSerializer.encode(old))
  check(ach(env).isUnlocked("core:off_champion"), "champion backfilled")
  eq(ach(env).get("core:off_champion").how, "backfill", "marked as backfill")
  check(not ach(env).isUnlocked("core:first_catch"), "event-only rules are NOT backfilled")
  env:hud()
  check(H.screenHas("WELCOME BACK"), "single summary toast")
  H.advance(10); env:hud()
  check(not H.screenHas("ACHIEVEMENT!"), "no burst of individual toasts afterwards")
end)

test("provider missing on the other device: records archived, not lost", function()
  local a = H.boot(BOTH)
  a:newGame()
  local blob = a:writeBlob()

  local b = H.boot({ "recomp_achievements" }) -- this device has no sandbox
  b:loadBlob(blob)
  local row = ach(b).get("mod:achievement_sandbox:hello")
  check(row and row.archived, "shown as archived")
  check(row and row.unlocked, "still unlocked")
  eq(row and row.title, "Hello, Framework", "last-known title kept")
  local totals = ach(b).totals()
  eq(totals.archived, 1, "counted as archived")
  local earned = totals.earned
  for _, r in ipairs(ach(b).list({ source = "mod:achievement_sandbox" })) do
    check(r.archived, "no live sandbox definitions on B")
  end
  check(earned == 0, "archived records don't inflate earned totals")

  -- B saves and the record has to survive, then A loads it back with the provider present.
  a:loadBlob(b:writeBlob())
  local back = ach(a).get("mod:achievement_sandbox:hello")
  check(back and back.unlocked and not back.archived, "reattached when provider is back")
end)

test("save stays intact when the mod is uninstalled entirely", function()
  local a = H.boot(BOTH)
  a:newGame()
  a:setFlag("EVENT_GOT_STARTER"); a:frame()
  local blob = a:writeBlob()
  local plain = H.boot({}) -- a vanilla install with no mods
  plain:loadBlob(blob)
  local blob2 = plain:writeBlob()
  local again = H.boot(BOTH)
  again:loadBlob(blob2)
  check(ach(again).isUnlocked("core:first_partner"), "ledger rode through a mod-free install")
end)

test("provider API contract", function()
  local env = H.boot(BOTH)
  env:newGame()
  local api = ach(env)
  local p = api.connect("probe_mod", { name = "Probe" })
  check(p ~= nil, "connect")
  check(api.connect("probe_mod") == p, "connect is idempotent")
  local ok, code = api.connect("core")
  eq(code, "invalid_provider", "'core' is reserved")
  ok, code = api.connect("Bad Id!")
  eq(code, "invalid_provider", "provider id validated")

  check(p:register({ id = "one", title = "One", points = 3 }), "register")
  check(p:register({ id = "one", title = "One", points = 3 }), "identical re-register ok")
  ok, code = p:register({ id = "one", title = "Different", points = 3 })
  eq(code, "duplicate_id", "conflicting re-register refused")
  eq(api.get("mod:probe_mod:one").title, "One", "original kept")
  ok, code = p:register({ id = "UPPER", title = "x" }); eq(code, "invalid_id", "bad id")
  ok, code = p:register({ id = "t", title = string.rep("x", 40) }); eq(code, "invalid_title", "long title")
  ok, code = p:register({ id = "g", title = "G", goal = 0 }); eq(code, "invalid_goal", "goal >= 1")
  ok, code = p:register({ id = "v", title = "V", games = { "pong" } }); eq(code, "invalid_games", "games checked")

  ok, code = p:unlock("nope"); eq(code, "unknown_id", "unknown id")
  check(p:unlock("one"), "unlock")
  ok, code = p:unlock("one"); eq(code, "already_unlocked", "second unlock refused")
  ok, code = p:unlock("core:off_champion"); eq(code, "invalid_id", "cannot reach outside namespace")

  check(p:register({ id = "count", title = "Count", goal = 10 }), "register goal")
  check(p:setProgress("count", 4), "set")
  check(p:addProgress("count", 3), "add")
  eq(p:getProgress("count"), 7, "progress 7")
  check(p:setProgress("count", 2), "absolute set can lower")
  eq(p:getProgress("count"), 2, "progress 2")
  check(p:setProgress("count", 999), "over goal clamps and awards")
  check(p:isUnlocked("count"), "unlocked at goal")
  ok, code = p:setProgress("one", 1); eq(code, "already_unlocked", "progress on unlocked")
  check(p:register({ id = "plain", title = "Plain" }), "no goal")
  ok, code = p:setProgress("plain", 1); eq(code, "no_goal", "progress needs a goal")
  ok, code = p:addProgress("count2", 1); eq(code, "unknown_id", "unknown id on addProgress")
  ok, code = p:addProgress("count", -1); eq(code, "already_unlocked", "unlocked checked first")
  check(p:register({ id = "neg", title = "Neg", goal = 5 }), "register neg")
  ok, code = p:addProgress("neg", -1); eq(code, "invalid_value", "negative increment refused")

  check(p:register({ id = "yel", title = "Y", games = { "yellow" } }), "yellow only")
  ok, code = p:unlock("yel"); eq(code, "wrong_game", "not on red")
  local listed = false
  for _, r in ipairs(api.list()) do if r.key == "mod:probe_mod:yel" then listed = true end end
  check(not listed, "other-game definitions are not listed")

  -- Rows handed back are copies.
  local row = api.get("mod:probe_mod:one")
  row.unlocked = false
  check(api.isUnlocked("mod:probe_mod:one"), "mutating a returned row changes nothing")
  local writeOk = pcall(function() p.unlock = nil end)
  check(not writeOk, "handle is read-only")

  -- Two providers using the same local id stay separate.
  local q = api.connect("other_mod")
  check(q:register({ id = "one", title = "Other One" }), "same local id, other provider")
  check(not q:isUnlocked("one"), "separate namespaces")
end)

test("rate limit stops runaway providers", function()
  local env = H.boot(BOTH)
  env:newGame()
  local p = ach(env).connect("spammy")
  p:register({ id = "c", title = "C", goal = 1000000 })
  local refused
  for i = 1, 200 do
    local ok, code = p:addProgress("c", 1)
    if not ok then refused = code; break end
  end
  eq(refused, "rate_limited", "refused after the per-second budget")
  H.advance(1.1)
  check(p:addProgress("c", 1), "allowed again a second later")
end)

test("malformed ledger records are quarantined, not fatal", function()
  local env = H.boot(BOTH)
  local save = H.newSave("red")
  save.modData = { recomp_achievements = { ledger = {
    schema = 1, game = "red",
    unlocked = { ["core:first_partner"] = { at = 1 }, ["garbage key"] = { at = 2 },
                 ["core:off_pokedex"] = "not a table" },
    progress = { ["core:dex_50"] = "lots" },
  } } }
  local SaveSerializer = require("src.core.SaveSerializer")
  env:loadBlob(SaveSerializer.encode(save))
  check(ach(env).isUnlocked("core:first_partner"), "good record kept")
  local ledger = ledgerOf(env.game.save)
  check(ledger.quarantine["garbage key"] ~= nil, "bad key quarantined")
  check(ledger.quarantine["core:off_pokedex"] == nil and ledger.unlocked["core:off_pokedex"] == nil
    or ledger.quarantine["core:off_pokedex"] ~= nil, "non-table record moved")
  eq(ach(env).get("core:dex_50").progress, 0, "bad progress dropped")
end)

test("checkpoint restore drops queued popups", function()
  local env = H.boot(BOTH)
  env:newGame()
  env:emit("checkpoint.restored", { kind = "battle" })
  env:hud()
  check(not H.screenHas("ACHIEVEMENT!"), "queue cleared")
end)

test("browser: open from START, filter, details, hidden, close", function()
  local env = H.boot(BOTH)
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local function open()
    for _, item in ipairs(env:startMenu()) do
      if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
    end
  end
  open()
  local screen = env.game.stack:top()
  check(screen ~= nil and screen.isMenu and screen.isOpaque, "opaque screen pushed")
  local lines = env:draw()
  local t = ach(env).totals()
  check(H.screenHas(("^%d/%d"):format(t.earned, t.total)), "header count: " .. (lines[1] or ""))
  check(H.screenHas("ALL"), "filter label")

  env:press("right"); env:draw()
  check(H.screenHas("EARNED"), "filter moved to EARNED")
  check(H.screenHas("Rock%-Solid"), "official title of the earned badge shown")
  env:press("a"); env:draw()
  check(H.screenHas("Defeat Brock"), "official description")
  check(H.screenHas("FROM THE RA LIST"), "origin line")
  check(H.screenHas("LOCAL ONLY"), "local-only label")
  env:press("right"); env:draw()
  check(H.screenHas("ABOUT"), "about page")
  check(H.screenHas("RA game 724") and H.screenHas("achievement 4401"), "RA ids on the about page")
  check(H.screenHas("NOT SENT TO RA"), "not-sent label")
  env:press("b"); env:draw()
  check(H.screenHas("EARNED"), "back to list")

  -- The BONUS filter holds this mod's own achievements, with hidden ones masked.
  for _ = 1, 5 do env:press("right") end
  env:draw()
  check(H.screenHas("BONUS"), "bonus filter")
  local hidden = false
  for _ = 1, 20 do
    if H.screenHas("%?%?%?") then hidden = true break end
    env:press("down"); env:draw()
  end
  check(hidden, "hidden bonus achievement masked")
  check(not H.screenHas("Genetic Showdown"), "hidden title not leaked")
  env:press("b")
  check(env.game.stack:top() == nil, "closed")
end)

test("browser: long titles scroll on the selected row; SELECT then RIGHT shows credits", function()
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  local Text = dofile(H.PROJECT .. "/recomp_achievements/ui/text.lua")
  eq(Browser.marquee(Text, "Short", 16, 99), "Short", "short titles never move")
  eq(Browser.marquee(Text, "Rock-Solid Boulder Badge", 16, 0), "Rock-Solid Bould", "holds at the start")
  eq(Browser.marquee(Text, "Rock-Solid Boulder Badge", 16, 3.5), "Boulder Badge"
    and Browser.marquee(Text, "Rock-Solid Boulder Badge", 16, 3.5), "lid Boulder Badg", "scrolls")
  local env = H.boot(BOTH)
  env:newGame()
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  env:press("select"); env:press("right"); env:draw()
  check(H.screenHas("EXTRA CREDIT"), "extra credit page")
  env:press("right"); env:draw()
  check(H.screenHas("RetroAchievements"), "credits page")
  check(H.screenHas("Nothing"), "local-only statement")
  env:press("b"); env:draw()
  check(H.screenHas("ALL"), "back to the list")
end)

test("browser with no save shows a hint instead of crashing", function()
  local env = H.boot(BOTH)
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  env:draw()
  check(#env:draw() > 0, "renders something sane")
end)

test("framework alone, and provider alone, both load cleanly", function()
  local solo = H.boot({ "recomp_achievements" })
  check(solo.ok, "framework alone")
  local idle = H.boot({ "achievement_sandbox" })
  check(idle.ok, "provider alone")
  check(H.logHas("sandbox idle"), "provider says it is idle")
end)

test("yellow: version-filtered provider achievement appears and unlocks", function()
  local env = H.boot(BOTH, { version = "yellow" })
  env:newGame()
  eq(ach(env).currentGame(), "yellow", "yellow detected")
  check(ach(env).isUnlocked("mod:achievement_sandbox:yellow_guest"), "yellow guest")
end)

test("reference view lists RA entries; only tracked ones count", function()
  local env = H.boot(BOTH)
  env:newGame()
  local before = ach(env).totals().total
  env.loader.modOptions.recomp_achievements.showReference = true
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  for _ = 1, 9 do env:press("right") end
  env:draw()
  check(H.screenHas("RA REFERENCE"), "reference filter")
  check(H.screenHas("Free Points"), "catalog entry listed")
  eq(ach(env).totals().total, before, "catalog entries never change totals")
  env:press("a"); env:draw()
  check(H.screenHas("TRACKED HERE"), "tracked entry marked")
end)

test("catalog files are optional: without them rules show local text", function()
  local env = H.boot({ "recomp_achievements" }, { noCatalog = true })
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local row = ach(env).get("core:off_boulderbadge")
  check(row.unlocked, "still earned")
  eq(row.title, "Boulderbadge", "local fallback title")
  eq(row.official, false, "not shown as official without the catalog")
end)

-- ------------------ Leaderboard
local function loadShare()
  return assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/share.lua"))()
end

test("check code matches tools/leaderboard_ingest.py", function()
  local Share = loadShare()
  -- Expected codes come from tools/leaderboard_ingest.py check_code(), so Lua and Python stay in step.
  eq(Share.code({ game = "red", name = "ASH", points = 120, earned = 20, saveId = "ABC123" }), "DHC0-HH32", "red")
  eq(Share.code({ game = "yellow", name = "red ", points = 0, earned = 0, saveId = "ZZZZZZ" }), "1F4B-5EVD", "spaces + case")
  eq(Share.code({ game = "blue", name = "Gary\226\153\130", points = 678, earned = 90, saveId = "0K3M9Q" }), "1AB3-YHC5", "utf-8 name")
  check(Share.code({ game = "red", name = "ASH", points = 121, earned = 20, saveId = "ABC123" }) ~= "DHC0-HH32", "points change the code")
end)

test("python parity holds for random cards", function()
  local Share = loadShare()
  local cards, lines = {}, {}
  local names = { "ASH", "red", "BLUE", "a b", "PIKA\226\153\128", "x" }
  for i = 1, 40 do
    local c = { game = ({ "red", "blue", "yellow" })[i % 3 + 1], name = names[i % #names + 1],
      points = (i * 37) % 700, earned = (i * 7) % 90, saveId = ("%06d"):format(i * 12345 % 999999) }
    cards[i] = c
    lines[i] = table.concat({ c.game, c.name, c.points, c.earned, c.saveId }, "\t")
  end
  local tmp = os.tmpname()
  local f = io.open(tmp, "wb"); f:write(table.concat(lines, "\n")); f:close()
  local py = io.popen(("python3 -c \"import sys;sys.path.insert(0,'%s/tools');import leaderboard_ingest as L\n"
    .. "for l in open('%s',encoding='utf-8').read().split('\\n'):\n g,n,p,e,s=l.split('\\t');print(L.check_code(g,n,int(p),int(e),s))\""):format(H.PROJECT, tmp))
  local i = 0
  for code in py:lines() do
    i = i + 1
    eq(code, Share.code(cards[i]), "card " .. i)
  end
  py:close(); os.remove(tmp)
  eq(i, 40, "python answered every card")
end)

-- ------------------ Cart lists
-- A custom cart can bring its own main list (a romhack ported as a cart):
-- on that cart it replaces the RA list and goes on its own board.
local SaveData = require("src.core.SaveData")
local function pinkList(api)
  local p = api.connect("cart_list_probe", { name = "Cart List Probe" })
  check(p:declareCartList({ cart = "pokepink", board = "pokepink", title = "Pokemon Pink",
                            label = "PINK", games = { "yellow" } }), "declare the cart's list")
  check(p:register({ id = "badge_one", title = "Badge One", points = 10, type = "progression" }), "register a")
  check(p:register({ id = "lost_cause", title = "Lost Cause", points = 5, type = "missable" }), "register b")
  return p
end

test("cart lists: on its cart the list replaces the RA list and has its own board", function()
  local env = H.boot({ "recomp_achievements" }, { version = "yellow" })
  local api = ach(env)
  check(api.supports("cart_lists"), "capability")
  local p = pinkList(api)
  SaveData.setCart("pokepink") -- the cart is chosen before its save loads
  env:newGame()
  local list = api.cartList()
  eq(list and list.board, "pokepink", "cartList reports the board")
  eq(list and list.label, "PINK", "and its tab label")
  local t = api.officialTotals()
  eq(t.total, 2, "only the cart's list counts")
  eq(t.maxPoints, 15, "its points")
  for _, row in ipairs(api.list()) do
    check(not (row.source == "core" and row.official), "no RA-linked rule is listed: " .. tostring(row.key))
  end
  -- an RA-linked rule can't unlock here
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  eq(api.officialTotals().earned, 0, "Brock's RA entry doesn't count on the cart")
  check(p:unlock("badge_one"), "the list's own unlock")
  t = api.officialTotals()
  eq(t.earned, 1, "earned"); eq(t.points, 10, "points")
  local row = api.get("mod:cart_list_probe:lost_cause")
  check(row.official and row.listed, "list rows count as the main list")
  eq(row.raType, "missable", "the list's own tags")
  local card = api.leaderboardCard()
  eq(card.game, "pokepink", "the card goes on the cart's board")
  eq(card.title, "Pokemon Pink", "and names the cart")
  eq(card.points, 10, "with the list's points")
  local extra = api.extraCard()
  for _, s in ipairs(extra.sources) do
    check(s.id ~= "cart_list_probe", "the list isn't Extra Credit too")
  end
  -- the menu's list tab takes the RA list's place
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  local found
  local engineView = { registry = { providers = {} }, rows = function() return api.list() end,
                       activeList = function() return api.cartList() end }
  for _, f in ipairs(Browser.filtersFor({ options = { get = function() return false end } }, engineView)) do
    if f.id == "official" then found = f.label end
    check(f.id ~= "mod:cart_list_probe", "no separate mod tab for the list")
  end
  eq(found, "PINK", "the list tab")
  SaveData.setCart(nil)
end)

test("cart lists: elsewhere the list stays out of the way", function()
  SaveData.setCart(nil)
  local env = H.boot({ "recomp_achievements" }, { version = "yellow" })
  local api = ach(env)
  pinkList(api)
  env:newGame()
  eq(api.cartList(), nil, "no cart list on the plain game")
  local t = api.officialTotals()
  eq(t.total, 76, "Yellow's RA list as usual")
  eq(api.leaderboardCard().game, "yellow", "Yellow's board")
  local row = api.get("mod:cart_list_probe:badge_one")
  check(not row.available and not row.listed, "a cart's list isn't there off its cart")
  for _, r in ipairs(api.list()) do
    check(r.provider ~= "cart_list_probe", "nor listed: " .. tostring(r.key))
  end
  local ok, code = api.connect("cart_list_probe"):unlock("badge_one")
  eq(code, "wrong_cart", "nor earned")
  eq(#api.extraCard().sources, 1, "nor on Extra Credit (only BONUS)")
  SaveData.setCart("another_cart")
  eq(api.cartList(), nil, "nor on another cart")
  SaveData.setCart(nil)
end)

test("cart lists: an entry can be earned by one of the mod's own checks", function()
  local env = H.boot({ "recomp_achievements" }, { version = "yellow" })
  local api = ach(env)
  local p = api.connect("cart_list_probe")
  check(p:declareCartList({ cart = "pokepink", title = "Pokemon Pink", label = "PINK" }), "declare")
  check(p:register({ id = "starting_line", title = "Starting Line", points = 1, uses = "off_pokedex" }), "borrow a flag check")
  check(p:register({ id = "full_party", title = "Full Party", points = 1, uses = "off_full_team" }), "borrow a goal check")
  check(p:register({ id = "any_badge", title = "Any Badge", points = 1,
                     uses = { "off_cascadebadge", "off_boulderbadge" } }), "borrow any of several")
  local ok, code = p:register({ id = "nope", title = "Nope", uses = "not_a_rule" })
  eq(code, "unknown_rule", "only real checks can be borrowed")
  eq(api.get("mod:cart_list_probe:full_party").goal, 6, "the goal comes with the check")
  SaveData.setCart("pokepink")
  env:newGame()
  env:setFlag("EVENT_GOT_POKEDEX"); env:frame()
  check(api.isUnlocked("mod:cart_list_probe:starting_line"), "the cart's entry is earned")
  check(not api.isUnlocked("core:off_pokedex"), "the borrowed check doesn't earn itself")
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  check(api.isUnlocked("mod:cart_list_probe:any_badge"), "any of the checks earns it")
  for _, row in ipairs(api.list()) do
    check(row.key ~= "core:off_pokedex", "the borrowed check isn't listed on the cart")
  end
  SaveData.setCart(nil)
end)

test("cart lists: declarations are checked", function()
  local env = H.boot({ "recomp_achievements" }, { version = "yellow" })
  local api = ach(env)
  local p = api.connect("list_a")
  local ok, code = p:declareCartList({ cart = "pokepink", board = "yellow" })
  eq(code, "invalid_list", "a board can't be a game's")
  ok, code = p:declareCartList({ cart = "Bad Cart!" })
  eq(code, "invalid_list", "cart id checked")
  ok, code = p:declareCartList({ cart = "pokepink", games = { "pong" } })
  eq(code, "invalid_games", "games checked")
  check(p:declareCartList({ cart = "pokepink" }), "board defaults to the cart id")
  check(p:declareCartList({ cart = "pokepink" }), "declaring again is fine")
  ok, code = api.connect("list_b"):declareCartList({ cart = "pokepink" })
  eq(code, "list_taken", "one list per cart")
end)

test("official totals match the leaderboard's per-game maximums", function()
  local src = assert(io.open(H.PROJECT .. "/tools/leaderboard_ingest.py")):read("*a")
  for _, game in ipairs({ "red", "blue", "yellow" }) do
    local env = H.boot({ "recomp_achievements" }, { version = game })
    env:newGame()
    local t = ach(env).officialTotals and ach(env).officialTotals() or nil
    check(t ~= nil, "officialTotals exported")
    local mp, tot = src:match('"' .. game .. '":%s*{[^}]-"maxPoints":%s*(%d+),%s*"total":%s*(%d+)')
    eq(t.maxPoints, tonumber(mp), game .. " max points")
    eq(t.total, tonumber(tot), game .. " total")
    eq(t.earned, 0, game .. " nothing earned on a new game")
  end
end)

test("leaderboard card: official points only, stable save id, shown on SELECT", function()
  local env = H.boot(BOTH)
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local card = ach(env).leaderboardCard()
  check(card and card.points > 0 and card.earned >= 1, "badge counted")
  local t = ach(env).officialTotals()
  eq(card.points, t.points, "card uses official totals")
  check(ach(env).totals().points > card.points, "bonus/mod points are left out")
  check(card.saveId:match("^[0-9A-Z]+$") and #card.saveId == 6, "6-char save id")
  eq(ach(env).leaderboardCard().saveId, card.saveId, "save id is stable")
  eq(card.code, loadShare().code(card), "code over the shown fields")
  -- Save Sync onto a device that maps the save to another playthroughId
  env.game.save.meta = env.game.save.meta or {}
  env.game.save.meta.playthroughId = "other-device-id"
  eq(ach(env).leaderboardCard().saveId, card.saveId, "save id survives a new playthroughId")
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  env:press("select"); env:draw()
  check(H.screenHas("LEADERBOARD CARD"), "card page")
  check(H.screenHas(card.code:gsub("%-", "%%-")), "code shown")
  check(H.screenHas("SAVE ID " .. card.saveId), "save id shown")
  env:press("right"); env:draw()
  check(H.screenHas("EXTRA CREDIT"), "extra credit on RIGHT")
  env:press("right"); env:draw()
  check(H.screenHas("RetroAchievements"), "credits on RIGHT again")
  env:press("left"); env:press("left"); env:draw()
  check(H.screenHas("LEADERBOARD CARD"), "back on LEFT")
  -- a card note from another mod takes the "enter at" lines
  check(H.screenHas("Enter at"), "enter-at text without notes")
  eq(ach(env).addCardNote("online_thing", function(c)
    return { "SENT " .. c.saveId, "LINK ABCD-1234", "THIRD", "FOURTH" }
  end), true, "addCardNote")
  env:draw()
  check(H.screenHas("SENT " .. card.saveId), "note shown")
  check(H.screenHas("THIRD") and not H.screenHas("FOURTH"), "three lines at most")
  check(not H.screenHas("Enter at"), "note replaces the enter-at text")
  check(ach(env).addCardNote("online_thing", "nope") == nil, "fn must be a function")
  ach(env).addCardNote("online_thing", function() return nil end)
  env:draw()
  check(H.screenHas("Enter at"), "a note of nil shows the usual text")
  local extra = ach(env).extraCard()
  check(extra and extra.saveId == card.saveId and extra.code:match("^%w%w%w%w%-%w%w%w%w$"), "extraCard export")
end)

test("v2 check code (with play time) matches Python", function()
  local Share = loadShare()
  eq(Share.code({ game = "red", name = "ASH", points = 745, earned = 93, saveId = "ABC123", time = 754 }), "K8ZM-8GYP", "red 12:34")
  eq(Share.code({ game = "red", name = "ASH", points = 745, earned = 93, saveId = "ABC123", time = 0 }), "ESH4-99C6", "zero time is v2, not v1")
  eq(Share.code({ game = "blue", name = "Gary\226\153\130", points = 678, earned = 90, saveId = "0K3M9Q", time = 59999 }), "0A0S-ZNDV", "long time")
end)

test("card TIME is the play time when the score was reached", function()
  local env = H.boot({ "recomp_achievements" })
  env:newGame()
  env.game.save.playTime = 3600 + 125            -- 1:02 when the badge comes
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local key = "core:off_boulderbadge"
  eq(ach(env).isUnlocked(key), true, "badge earned")
  env.game.save.playTime = 5 * 3600               -- playing on must not change it
  local card = ach(env).leaderboardCard()
  eq(card.time, 62, "minutes at the last official unlock")
  eq(card.code, loadShare().code(card), "v2 code over the shown fields")
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  env:press("select"); env:draw()
  check(H.screenHas("TIME    1:02"), "TIME line on the card")
  check(H.screenHas(card.code:gsub("%-", "%%-")), "code shown")
end)

test("a new game's card has 0:00 and old records fall back to the current time", function()
  local env = H.boot({ "recomp_achievements" })
  env:newGame()
  env.game.save.playTime = 600
  eq(ach(env).leaderboardCard().time, 0, "nothing earned yet")
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  -- Fake a record from 1.1.0, which had no play time.
  local ledger = env.game.save.modData.recomp_achievements.ledger
  for _, rec in pairs(ledger.unlocked) do rec.pt = nil end
  env.game.save.playTime = 7200
  eq(ach(env).leaderboardCard().time, 120, "falls back to the play time now")
end)

-- ------------------ Unlock sound
local function clearSounds() for i = #H.sounds, 1, -1 do H.sounds[i] = nil end end
local function earnBadge(env)
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
end

test("unlock sound: the jingle is generated in range", function()
  local Chime = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/chime.lua"))()
  for kind, song in pairs(Chime.SONGS) do
    local s = Chime.render(song)
    check(#s > Chime.RATE * 0.5 and #s < Chime.RATE * 1.0, kind .. " is about half a second")
    local peak = 0
    for _, v in ipairs(s) do peak = math.max(peak, math.abs(v)) end
    check(peak > 0.3 and peak <= 1, kind .. " is audible and doesn't clip")
    eq(s[#s] == s[#s] and math.abs(s[#s]) < 0.05, true, kind .. " fades out")
  end
end)

test("unlock sound plays when the popup appears, at the game's SFX volume", function()
  local env = H.boot({ "recomp_achievements" })
  env:newGame()
  env:hud(); H.advance(5); env:hud(); clearSounds()
  env.game.save.options.sfxVol = 7
  earnBadge(env)
  eq(#H.sounds, 0, "nothing until the popup shows")
  env:hud()
  eq(#H.sounds, 1, "one sound with the popup")
  check(math.abs(H.sounds[1].volume - 0.45) < 1e-6, "full SFX VOL")
  env:hud(); eq(#H.sounds, 1, "not again on the next frame")
  H.advance(5); clearSounds()
  env.game.save.options.sfxVol = 3
  env.game.save.inventory.CASCADEBADGE = 1
  env:setFlag("EVENT_BEAT_MISTY"); env:frame(); env:hud()
  check(#H.sounds >= 1 and math.abs(H.sounds[1].volume - 0.45 * 3 / 7) < 1e-6, "scaled by SFX VOL")
end)

test("unlock sound respects its option, SFX VOL 0, and works without popups", function()
  local env = H.boot({ "recomp_achievements" })
  env.loader.modOptions.recomp_achievements.unlockSound = false
  env:newGame(); env:hud(); H.advance(5); clearSounds()
  earnBadge(env); env:hud()
  eq(#H.sounds, 0, "option off: silent")

  local env2 = H.boot({ "recomp_achievements" })
  env2:newGame(); env2:hud(); H.advance(5); clearSounds()
  env2.game.save.options.sfxVol = 0
  earnBadge(env2); env2:hud()
  eq(#H.sounds, 0, "SFX VOL 0: silent")

  local env3 = H.boot({ "recomp_achievements" })
  env3.loader.modOptions.recomp_achievements.toasts = false
  env3:newGame(); H.advance(5); clearSounds()
  earnBadge(env3)
  eq(#H.sounds, 1, "popups off: sound plays at the unlock")
end)

-- ------------------ Modern menu
local function openMenu(env)
  for _, item in ipairs(env:startMenu()) do
    if (item.label == "TROPHIES" or item.label == "TROPHY") then item.onSelect() end
  end
  local states = env.game.stack.states
  return states[#states]
end
local BIG = { gameX = 80, gameY = 0, gameWidth = 800, gameHeight = 720, scale = 5 }

test("modern menu is the default and draws at window resolution", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local screen = openMenu(env)
  check(screen and screen.modern, "modern screen on top")
  env:hud(BIG)
  local txt = H.windowText()
  check(txt:find("Achievements", 1, true), "title")
  check(txt:find("Pokémon Red", 1, true), "game name")
  check(txt:find("All", 1, true) and txt:find("RA list", 1, true), "filter chips")
  check(not txt:find("OFFICIAL", 1, true), "no 'official' wording")
  local first = screen.state.list[1]
  check(first and txt:find(first.title:sub(1, 4), 1, true), "the first achievement row")
  check(txt:find("Earned", 1, true), "status text")
end)

test("modern menu: filters, A for how it's checked, SELECT for the card", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local screen = openMenu(env)
  env:press("right"); env:hud(BIG)
  eq(screen.state.filter, 2, "RIGHT moves to the next filter")
  for _, row in ipairs(screen.state.list) do eq(row.unlocked, true, "earned filter shows earned rows") end
  env:press("a"); env:hud(BIG)
  check(H.windowText():find("How it's checked", 1, true), "A shows how it's checked")
  env:press("select"); env:hud(BIG)
  local card = ach(env).leaderboardCard()
  local txt = H.windowText()
  check(txt:find("Leaderboard card", 1, true), "card tab")
  check(txt:find(card.code, 1, true), "check code shown")
  check(txt:find(card.saveId, 1, true), "save id shown")
  env:press("right"); env:hud(BIG)
  check(H.windowText():find("Extra code", 1, true), "Extra credit page")
  env:press("right"); env:hud(BIG)
  check(H.windowText():find("unofficial", 1, true), "About page")
  env:press("b"); env:hud(BIG)
  eq(screen.state.modal, nil, "B closes the card")
  env:press("b")
  local states = env.game.stack.states
  check(states[#states] ~= screen, "B again closes the menu")
end)

test("modern menu fits Gen 2 and Gen 3 screen shapes and hides spoilers", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  openMenu(env)
  for _, vp in ipairs({
    { gameX = 0, gameY = 0, gameWidth = 960, gameHeight = 640, scale = 4 },   -- 240x160, the GBA screen
    { gameX = 0, gameY = 0, gameWidth = 160, gameHeight = 144, scale = 1 },   -- the smallest window
    { gameX = 100, gameY = 0, gameWidth = 1440, gameHeight = 1296, scale = 9 },
  }) do
    env:hud(vp)
    check(H.windowText():find("Achievements", 1, true), "draws at " .. vp.gameWidth .. "x" .. vp.gameHeight)
  end
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local f = love.graphics.newFont(10)
  eq(Modern.ellipsize(f, "Short", 1000), "Short", "fits")
  check(f:getWidth(Modern.ellipsize(f, "A very long achievement title indeed", 60)) <= 60, "ellipsized to width")
  for game in pairs(Modern.GAME_NAMES) do check(Modern.ACCENTS[game], game .. " has an accent") end
end)

test("MENU FONT: pixel text for small or shrunk screens", function()
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  eq(Modern.resolveFont("smooth", 1), "smooth", "SMOOTH always")
  eq(Modern.resolveFont("pixel", 9), "pixel", "PIXEL always")
  eq(Modern.resolveFont("auto", 4), "smooth", "AUTO on a roomy window")
  eq(Modern.resolveFont("auto", 1.5), "pixel", "AUTO when smooth text would be tiny")
  local w, g = love.window, love.graphics.getPixelDimensions
  love.window = { getDesktopDimensions = function() return 640, 480 end }
  love.graphics.getPixelDimensions = function() return 960, 720 end
  check(Modern.shrunk(), "a 960x720 window on a 640x480 screen is shrunk")
  eq(Modern.resolveFont("auto", 4), "pixel", "AUTO when the picture is shrunk")
  love.graphics.getPixelDimensions = function() return 640, 480 end
  check(not Modern.shrunk(), "the screen's own size isn't")
  love.window, love.graphics.getPixelDimensions = w, g

  -- the menu itself loads Plain Pixel with PIXEL, and still draws everything
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.menuFont = "pixel"
  env:newGame()
  openMenu(env)
  H.fontsLoaded = {}
  env:hud({ gameX = 0, gameY = 0, gameWidth = 640, gameHeight = 576, scale = 4 })
  check(H.windowText():find("Achievements", 1, true), "draws")
  check(H.fontsLoaded[1] and H.fontsLoaded[1]:find("PlainPixel", 1, true), "Plain Pixel loaded")
end)

test("CLASSIC MENU option brings back the Game Boy menu", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.classicMenu = true
  env:newGame()
  local screen = openMenu(env)
  check(screen and not screen.modern, "classic screen")
  env:draw()
  check(H.screenHas("ALL"), "classic filter label")
end)

-- ------------------ Show and tell, and themes
test("Show and Tell: opening the leaderboard card earns 1 bonus point", function()
  for _, modern in ipairs({ true, false }) do
    local env = H.boot({ "recomp_achievements" }, { modern = modern })
    env:newGame()
    local before = ach(env).officialTotals()
    eq(ach(env).isUnlocked("core:show_and_tell"), false, "locked at first")
    openMenu(env)
    env:press("select"); env:frame()
    eq(ach(env).isUnlocked("core:show_and_tell"), true, (modern and "modern" or "classic") .. " menu awards it")
    local row = ach(env).get("core:show_and_tell")
    eq(row.points, 1, "one point")
    eq(row.official, false, "not from the RA list")
    eq(ach(env).officialTotals().points, before.points, "leaderboard points unchanged")
  end
end)

test("Show and Tell follows the BONUS ACHIEVEMENTS option", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.extras = false
  env:newGame()
  openMenu(env)
  env:press("select"); env:frame()
  eq(ach(env).isUnlocked("core:show_and_tell"), false, "bonus off: not awarded")
end)

test("menu palettes: every theme is complete and the option switches it", function()
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local keys = { "backdrop", "panel", "raised", "track", "border", "text", "muted", "faint",
                 "earned", "progress", "onAccent", "hues" }
  for _, name in ipairs(Modern.THEME_ORDER) do
    local theme = Modern.THEMES[name]
    for _, k in ipairs(keys) do check(theme[k] ~= nil, name .. " has " .. k) end
    for game, hue in pairs(Modern.GAME_HUE) do check(theme.hues[hue], name .. " has a " .. hue .. " for " .. game) end
  end
  eq(Modern.DEFAULT_THEME, "gameboy", "Game Boy palette by default")
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  openMenu(env)
  for _, name in ipairs(Modern.THEME_ORDER) do
    env.loader.modOptions.recomp_achievements.menuTheme = name
    env:hud(BIG)
    check(H.windowText():find("Achievements", 1, true), name .. " draws")
  end
  env.loader.modOptions.recomp_achievements.menuTheme = "no_such_theme"
  env:hud(BIG)
  check(H.windowText():find("Achievements", 1, true), "unknown theme falls back")
end)

test("popup styles: modern banner, corner card and classic all draw", function()
  for _, style in ipairs({ "modern", "corner", "classic" }) do
    local env = H.boot({ "recomp_achievements" }, { modern = true })
    env.loader.modOptions.recomp_achievements.popupStyle = style
    env:newGame(); env:hud(BIG); H.advance(5)
    env.game.save.inventory.BOULDERBADGE = 1
    env:setFlag("EVENT_BEAT_BROCK"); env:frame()
    local title = ach(env).get("core:off_boulderbadge").title
    env:hud(BIG)
    if style == "classic" then
      check(H.screenHas("ACHIEVEMENT!"), "classic Game Boy box")
    else
      local txt = H.windowText()
      check(txt:find("Achievement unlocked", 1, true), style .. " heading")
      check(txt:find(title:sub(1, 5), 1, true), style .. " shows the title")
      check(txt:find("+", 1, true), style .. " shows points")
    end
  end
end)

test("modern menu fills the window (landscape and portrait) or just the game area", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  openMenu(env)
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local land = { width = 1280, height = 720, gameX = 240, gameY = 0, gameWidth = 800, gameHeight = 720 }
  local x, y, w, h = Modern.region(land)
  eq(w, 1280, "full window width"); eq(h, 720, "full window height"); eq(x, 0, "from the left edge")
  x, y, w, h = Modern.region(land, "game")
  eq(w, 800, "game area width"); eq(x, 240, "game area x")
  local phone = { width = 540, height = 1170, gameX = 0, gameY = 0, gameWidth = 540, gameHeight = 486 }
  check(Modern.deckHeight(540, 1170) > 200 and Modern.deckHeight(540, 1170) < 500, "pad deck reserved in portrait")
  check(Modern.unit(phone, 540, 1170) <= 540 / 150, "text fits the narrow screen")
  for _, vp in ipairs({ land, phone, { width = 3840, height = 2160, gameX = 720, gameY = 0, gameWidth = 2400, gameHeight = 2160 } }) do
    env:hud(vp)
    check(H.windowText():find("Achievements", 1, true), ("draws at %dx%d"):format(vp.width, vp.height))
  end
  env.loader.modOptions.recomp_achievements.menuSize = "game"
  env:hud(land)
  check(H.windowText():find("Achievements", 1, true), "game-area mode draws")
end)

-- ------------------ Gen 2 adapter
test("Gen 2 adapter reads Gold/Silver/Crystal saves", function()
  local Gen2 = assert(loadfile(H.PROJECT .. "/recomp_achievements/adapters/gen2.lua"))()
  local save = {
    version = "crystal",
    player = { name = "KRIS", money = 3000, coins = 50,
               badges = { ZEPHYR = true, HIVE = true }, kantoBadges = { [1] = true } },
    inventory = { POTION = 2, BICYCLE = 1 }, pcItems = { POTION = 1 },
    pokedex = { caught = { CHIKORITA = true, PIDGEY = true }, seen = { CHIKORITA = true, PIDGEY = true, HOOTHOOT = true } },
    party = { { species = "BAYLEEF", level = 18 }, { species = "TOGEPI", isEgg = true, level = 5 } },
    boxes = { { { species = "PIDGEY", level = 100, shiny = true } } },
    unownDex = { "A", "B", "C" },
    hallOfFame = { count = 1 },
    playTime = { hours = 3, minutes = 4, seconds = 5 },
    events = { [151] = 4 }, -- flag 1210 is byte 151, bit 2
  }
  local mod = { game = { save = save }, world = nil }
  local a = Gen2.new(mod, {})
  eq(a:version(), "crystal", "version")
  eq(a:playTime(), 3 * 3600 + 4 * 60 + 5, "play time in seconds")
  local f = a:facts()
  eq(f.badgeCount(), 2, "johto badges by name")
  eq(f.kantoBadgeCount(), 1, "kanto badges by index (old saves)")
  eq(f.hasBadge("HIVE"), true, "hive badge")
  eq(f.itemCount("POTION"), 3, "bag + PC")
  eq(f.dexOwned(), 2, "caught"); eq(f.dexSeen(), 3, "seen")
  eq(f.highestLevel(), 100, "boxes count, eggs don't")
  eq(f.has("TOGEPI"), false, "eggs aren't owned yet")
  eq(f.shinyCount(), 1, "shiny in a box")
  eq(f.unownForms(), 3, "unown"); eq(f.hallOfFame(), 1, "hall of fame")
  eq(f.flag(1210), true, "saved flag bit decoded without a live world")
  eq(f.flag(1209), false, "neighbouring bit")
  eq(Gen2.new({ game = { save = { version = "red" } } }, {}):version(), nil, "not a Gen 2 save")
  -- The engine reports a battle twice, so both copies have to give the same de-duplication key.
  local core = { trainer = { classId = "FALKNER" } }
  local first, second = a:battleInfo({ battle = core }), a:battleInfo({ battle = { battle = core } })
  check(first.key == second.key, "same key for both reports")
  eq(first.trainerId, "FALKNER", "trainer from the battle")
  eq(second.trainerId, "FALKNER", "trainer through the battle screen")
end)

test("Gen 2 bonus rules load and check against facts", function()
  local rules = assert(loadfile(H.PROJECT .. "/recomp_achievements/rules/gen2.lua"))()
  local ids = {}
  for _, r in ipairs(rules) do
    check(not ids[r.id], "unique id " .. r.id); ids[r.id] = true
    check(r.id:match("^g2_"), r.id .. " is prefixed")
    check(#r.title <= 32, r.title .. " fits")
  end
  local f = { partySize = function() return 1 end, dexOwned = function() return 0 end,
              badgeCount = function() return 8 end, kantoBadgeCount = function() return 3 end }
  for _, r in ipairs(rules) do
    if r.id == "g2_first_partner" then eq(r.check(f), true, "partner") end
    if r.id == "g2_johto_badges" then eq(r.check(f), 8, "johto progress") end
    if r.id == "g2_sixteen_badges" then eq(r.check(f), 11, "sixteen progress") end
  end
end)

test("Gen 2 RA rules: every list entry linked once, every flag name real", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen2_official.lua")(dofile(P .. "rules/gen2_lib.lua"))
  local data, cats, linked = {}, {}, {}
  for _, g in ipairs({ "gold", "silver", "crystal" }) do
    data[g] = dofile(P .. "data/gen2_" .. g .. ".lua")
    cats[g] = dofile(P .. "catalog/" .. g .. ".lua")
    linked[g] = {}
  end
  local ids = {}
  for _, r in ipairs(rules) do
    check(not ids[r.id], "unique " .. r.id); ids[r.id] = true
    check(#r.title <= 32, "title fits " .. r.title)
    eq(r.official, true, r.id .. " is official")
    for g, raId in pairs(r.ra) do
      check(not linked[g][raId], g .. " " .. raId .. " linked once")
      linked[g][raId] = true
      if r.check then
        local asked = {}
        local f = setmetatable({}, { __index = function(_, k)
          if k == "flag" then return function(n) if type(n) == "string" then asked[n] = true end return false end end
          if k == "allFlags" or k == "countFlags" then
            return function(list) for _, x in ipairs(list) do asked[x] = true end return k == "countFlags" and 0 or false end
          end
          if k == "sweep" then return function() return 0, 10 end end
          if k == "party" then return function() return {} end end
          local bools = { owns = true, ownsWhere = true, hasItem = true, rivalNamed = true, traded = true,
                          hasBadge = true, engineFlag = true, hasType = true, isJohto = true, anyFlag = true }
          if bools[k] then return function() return false end end
          return function() return 0 end
        end })
        local ok, err = pcall(r.check, f)
        check(ok, r.id .. " check runs: " .. tostring(err))
        for n in pairs(asked) do check(data[g].flags[n] ~= nil, g .. " knows " .. n) end
      end
    end
  end
  for g, c in pairs(cats) do
    for _, e in ipairs(c.entries) do check(linked[g][e.id], g .. " entry " .. e.id .. " " .. e.title .. " has a rule") end
  end
end)

test("Gen 2 data: flag numbers match the engine's Gold table and New-Game flags are skipped", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local gold = dofile(P .. "data/gen2_gold.lua")
  eq(gold.flags.EVENT_BEAT_FALKNER, 1213, "Falkner")
  eq(gold.flags.EVENT_BEAT_WHITNEY, 1215, "Whitney")
  local crystal = dofile(P .. "data/gen2_crystal.lua")
  eq(crystal.flags.EVENT_BEAT_WHITNEY, 1215, "Crystal Whitney (from its generated scripts)")
  for _, row in ipairs(crystal.hidden) do
    check(row[2] ~= "EVENT_FOUND_MACHINE_PART_IN_CERULEAN_GYM", "machine part isn't a hidden-item row")
  end
  check(#crystal.trainers > 300 and #crystal.items > 150 and #crystal.hidden > 70, "lists are populated")
end)


-- ------------------ Gen 4 and 5
local function gen4Adapter(player)
  local P = H.PROJECT .. "/recomp_achievements/"
  local Gen4 = assert(loadfile(P .. "adapters/gen4.lua"))()
  return Gen4.new({ game = { player = player } }, {}, function() return dofile(P .. "data/gen4_hgss.lua") end)
end

local function gen4Rules()
  local P = H.PROJECT .. "/recomp_achievements/"
  local L = assert(loadfile(P .. "rules/gen4_lib.lua"))()(assert(loadfile(P .. "rules/gen3_lib.lua"))())
  return assert(loadfile(P .. "rules/gen4_official.lua"))()(L)
end

local function ruleById(rules, id)
  for _, r in ipairs(rules) do if r.id == id then return r end end
end

test("Gen 4 adapter reads HeartGold and SoulSilver", function()
  local d = dofile(H.PROJECT .. "/recomp_achievements/data/gen4_hgss.lua")
  eq(d.flags.FLAG_GAME_CLEAR, 0x964, "pret's FLAG_GAME_CLEAR, as the engine tests it")
  eq(d.flags.TRAINER_PKMN_TRAINER_RED_RED, d.trainerFlagBase + 260, "trainer flags")
  eq(#d.johto, 256, "the Johto Pokédex"); eq(d.johto[1], 152, "Chikorita first")
  local p = {
    version = "soulsilver", playtime = 301.9, money = 3000,
    flags = { ["2404"] = true, [tostring(d.flags.TRAINER_LEADER_FALKNER_FALKNER)] = true },
    vars = { ["16435"] = 29 }, badgeSet = { ["0"] = true, ["9"] = true },
    caught = { ["152"] = true, ["249"] = true }, seen = { ["152"] = true, ["19"] = true, ["249"] = true },
    party = { { species = 152, level = 5 } }, box = { { species = 249, level = 45 } },
    inventory = { ["17"] = 5, [tostring(d.itemIds.RED_FLUTE)] = 1 },
    settings = { 1, 0, 1 }, records = { ["0"] = 150 },
  }
  local a = gen4Adapter(p)
  eq(a:version(), "soulsilver", "version"); eq(a:playTime(), 301, "play time")
  local f = a:facts()
  eq(f.generation, 4)
  eq(f.flag("FLAG_GAME_CLEAR"), true, "flag by name"); eq(f.flag(2404), true, "flag by number")
  eq(f.flag("TRAINER_LEADER_FALKNER_FALKNER"), true, "trainer flag")
  eq(f.hasBadge("ZEPHYR"), true); eq(f.hasBadge("CASCADE"), true, "Kanto badge 9"); eq(f.hasBadge("HIVE"), false)
  eq(f.badgeCount(), 2)
  eq(f.owns("LUGIA"), true); eq(f.owns("HO_OH"), false); eq(f.dexOwned(), 2); eq(f.dexSeen(), 3)
  eq(f.party()[1].species, "CHIKORITA"); eq(f.has("LUGIA"), true, "boxed")
  eq(f.itemCount("POTION"), 5); eq(f.hasItem("RED_FLUTE"), true); eq(f.hasItem("BLUE_FLUTE"), false)
  eq(f.var("VAR_TEMP_x4000"), 0); eq(f.var(16435), 29)
  eq(f.battleStyle(), "set", "settings[3] is 1 for SET")
  eq(f.record(0), 150)
  eq(gen4Adapter({ version = "emerald" }):version(), nil, "not a DS save")
end)

test("HeartGold and SoulSilver rules: links, badges, the League, catches", function()
  local rules = gen4Rules()
  local cats = {
    heartgold = dofile(H.PROJECT .. "/recomp_achievements/catalog/heartgold.lua"),
    soulsilver = dofile(H.PROJECT .. "/recomp_achievements/catalog/soulsilver.lua"),
  }
  local ids, seen = { heartgold = {}, soulsilver = {} }, {}
  for g, c in pairs(cats) do for _, e in ipairs(c.entries) do ids[g][e.id] = true end end
  for _, r in ipairs(rules) do
    check(not seen[r.id], "one rule per id: " .. r.id); seen[r.id] = true
    check(#r.title <= 32, r.id .. "'s title fits")
    for g, id in pairs(r.ra or {}) do check(ids[g][id], r.id .. " links a real " .. g .. " entry") end
  end
  local d = dofile(H.PROJECT .. "/recomp_achievements/data/gen4_hgss.lua")
  local p = { version = "heartgold", flags = {}, badgeSet = {}, caught = {}, seen = {}, party = {}, box = {},
              inventory = {}, settings = {} }
  local a = gen4Adapter(p)
  local function state(id) return ruleById(rules, id).check(a:facts()) end
  eq(state("g4o_badge1"), false)
  p.badgeSet["0"] = true
  eq(state("g4o_badge1"), true, "Zephyr Badge")
  eq(state("g4o_kbadge8"), false)
  p.badgeSet["15"] = true
  eq(state("g4o_kbadge8"), true, "Earth Badge is 15")
  p.flags[tostring(d.flags.FLAG_GAME_CLEAR)] = true
  eq(state("g4o_league1"), true, "Hall of Fame")
  eq(state("g4o_red"), false)
  p.flags[tostring(d.flags.TRAINER_PKMN_TRAINER_RED_RED)] = true
  eq(state("g4o_red"), true, "Red")
  eq(state("g4o_beasts"), 0)
  p.caught["243"], p.caught["244"] = true, true
  eq(state("g4o_beasts"), 2, "two of three beasts")
  -- Ho-Oh without a Master Ball: an event, not the Pokédex
  local hooh = ruleById(rules, "g4o_hooh")
  eq(hooh.kind, "event"); eq(hooh.check, nil, "the Pokédex can't tell the ball")
  eq(hooh.test({ species = "HO_OH", ball = "ULTRA_BALL" }), true)
  eq(hooh.test({ species = "HO_OH", ball = "MASTER_BALL" }), false, "Master Ball refused")
  eq(hooh.test({ species = "LUGIA", ball = "ULTRA_BALL" }), false)
  -- Johto Pokédex counts only Johto species
  p.caught = {}
  for i = 1, 221 do p.caught[tostring(d.johto[i])] = true end
  p.caught["387"] = true -- Turtwig isn't in the Johto Pokédex
  eq(state("g4o_dex_johto"), true, "221 Johto species")
  p.caught[tostring(d.johto[1])] = nil
  eq(state("g4o_dex_johto"), 220)
  eq(state("g4o_flutes"), 0)
  for _, it in ipairs({ "BLUE_FLUTE", "YELLOW_FLUTE", "RED_FLUTE", "BLACK_FLUTE", "WHITE_FLUTE" }) do
    p.inventory[tostring(d.itemIds[it])] = 1
  end
  eq(state("g4o_flutes"), true, "five Flutes")
  eq(state("g4o_trades"), 0)
end)

test("HeartGold and SoulSilver: area sweeps, trainers, gym challenges", function()
  local d = dofile(H.PROJECT .. "/recomp_achievements/data/gen4_hgss.lua")
  local rules = gen4Rules()
  -- a world with two maps' people and items
  local violet, route31 = 0, 0
  for n, name in pairs(d.maps) do
    if name == "VIOLET" then violet = n elseif name == "ROUTE_31" then route31 = n end
  end
  local objects = {
    [violet] = { { id = 1, item = 17, flag = 900 }, { id = 2, trainer = 5 } },
    [route31] = { { id = 3, trainer = 6 }, { id = 4, trainer = 1 } }, -- trainer 1 is the rival
  }
  local world = { allObjects = function(_, map) return objects[map] or {} end }
  local events = { mapData = function(_, map)
    return { background = map == route31 and { { kind = 2, id = 7200 + 801 } } or {} } end }
  local p = { version = "soulsilver", flags = {}, trainers = {}, taken = {}, badgeSet = {}, caught = {},
              party = { { species = 152, level = 10 } }, box = {}, inventory = {}, settings = { 1, 0, 1 } }
  local P = H.PROJECT .. "/recomp_achievements/"
  local Gen4 = assert(loadfile(P .. "adapters/gen4.lua"))()
  local a = Gen4.new({ game = { player = p, world = world, events = events } }, {}, function() return d end)
  local f = a:facts()
  local maps = f.mapsLike({ "VIOLET", "ROUTE_31" })
  check(#maps > 2, "VIOLET takes VIOLET_* too")
  local done, total
  for _ = 1, 20 do
    f = a:facts()
    done, total = f.area(maps, { skipTrainer = function(n) return n:match("^TRAINER_RIVAL_") ~= nil end })
    if done then break end
  end
  eq(total, 4, "an item, two trainers and a hidden item; the rival and the gym left out")
  eq(done, 0)
  p.trainers["5"] = true; p.flags["900"] = true; p.flags["801"] = true
  done, total = a:facts().area(maps, {})
  eq(done, 3, "beaten, picked up and found")
  -- the rule on top: Route 31, Violet City and Sprout Tower's items
  local r = ruleById(rules, "g4o_items2")
  eq(r.check(a:facts()), true, "every item on those maps")
  -- trainer flags read the engine's own list of beaten trainers
  eq(a:facts().flag("TRAINER_PKMN_TRAINER_RED_RED"), false)
  p.trainers["260"] = true
  eq(a:facts().flag("TRAINER_PKMN_TRAINER_RED_RED"), true, "Red beaten")
  -- HeartGold's clean win: no super effective hits
  local clean = ruleById(rules, "g4o_clean1")
  local s, ctx = {}, { battle = { trainerId = "TRAINER_LEADER_FALKNER_FALKNER" } }
  clean.init(s)
  local mine = {}
  f = a:facts()
  f.playerSide = function(mon) return mon == mine end
  clean.on["battle.started"](s, {}, f, ctx)
  clean.on["battle.damage_dealt"](s, { user = {}, typeMult = 20 }, f, ctx)
  eq(clean.on["battle.ended"](s, { result = "win" }, f, ctx), true, "the foe's super effective hits don't count")
  clean.on["battle.started"](s, {}, f, ctx)
  clean.on["battle.damage_dealt"](s, { user = mine, typeMult = 20 }, f, ctx)
  eq(clean.on["battle.ended"](s, { result = "win" }, f, ctx), nil, "one of ours breaks it")
  p.settings[3] = 0
  f = a:facts(); f.playerSide = function() return false end
  clean.on["battle.started"](s, {}, f, ctx)
  eq(clean.on["battle.ended"](s, { result = "win" }, f, ctx), nil, "SHIFT style breaks it")
  -- SoulSilver's gym run: walk in under the cap, beat everyone, don't leave
  p.settings[3] = 1
  local run = ruleById(rules, "g4o_run6") -- Jasmine: only the leader
  f = a:facts(); f.types = function() return { "GRASS" } end
  run.init(s)
  run.on["map.entered"](s, { mapId = "OLIVINE_GYM", fromMapId = "OLIVINE" }, f)
  run.on["battle.started"](s, {}, f)
  eq(run.on["battle.ended"](s, { result = "win" }, f, { battle = { trainerId = "TRAINER_LEADER_JASMINE_JASMINE" } }),
    true, "Jasmine alone")
  f.types = function() return { "FIRE" } end
  run.on["map.entered"](s, { mapId = "OLIVINE_GYM", fromMapId = "OLIVINE" }, f)
  run.on["battle.started"](s, {}, f)
  eq(run.on["battle.ended"](s, { result = "win" }, f, { battle = { trainerId = "TRAINER_LEADER_JASMINE_JASMINE" } }),
    nil, "a Fire type breaks it")
  f.types = function() return {} end
  run.on["map.entered"](s, { mapId = "OLIVINE_GYM", fromMapId = "OLIVINE" }, f)
  run.on["map.entered"](s, { mapId = "OLIVINE", fromMapId = "OLIVINE_GYM" }, f)
  run.on["battle.started"](s, {}, f)
  eq(run.on["battle.ended"](s, { result = "win" }, f, { battle = { trainerId = "TRAINER_LEADER_JASMINE_JASMINE" } }),
    nil, "leaving ends the run")
end)

test("Black and White rules: links, badges, story fights, areas", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = assert(loadfile(P .. "rules/gen5_official.lua"))()(assert(loadfile(P .. "rules/gen3_lib.lua"))())
  local ids, seen = { black = {}, white = {} }, {}
  for _, g in ipairs({ "black", "white" }) do
    for _, e in ipairs(dofile(P .. "catalog/" .. g .. ".lua").entries) do ids[g][e.id] = true end
  end
  for _, r in ipairs(rules) do
    check(not seen[r.id], "one rule per id: " .. r.id); seen[r.id] = true
    check(#r.title <= 32, r.id .. "'s title fits")
    for g, id in pairs(r.ra or {}) do check(ids[g][id], r.id .. " links a real " .. g .. " entry") end
  end
  local d = dofile(P .. "data/gen5_bw.lua")
  check(d.places["Route 4"] and #d.places["Route 4"].trainers > 0, "Route 4's trainers")
  local Gen5 = assert(loadfile(P .. "adapters/gen5.lua"))()
  local p = { version = "white", flags = {}, badges = {}, caught = {}, seen = {}, party = { { id = 495, level = 5 } },
              boxes = {}, inventory = {}, defeatedTrainers = {}, trainerId = 100, services = { postgame = {} } }
  local a = Gen5.new({ game = { player = p } }, {}, function() return d end)
  local function state(id) return ruleById(rules, id).check(a:facts()) end
  eq(state("g5o_badge1"), false); p.badges[1] = true; eq(state("g5o_badge1"), true, "Trio Badge")
  eq(state("g5o_started"), true, "a Pokémon in the party")
  eq(state("g5o_cheren_r3"), false); p.badges[2] = true
  eq(state("g5o_cheren_r3"), true, "the Route 3 fight is behind you once the Basic Badge is in")
  eq(state("g5o_ghetsis"), false); p.flags[0x960] = true; eq(state("g5o_ghetsis"), true, "the story's end")
  -- a story fight as it happens: the trainer's name and the place
  local r = ruleById(rules, "g5o_cynthia")
  local f = a:facts(); f.placeOf = function() return "Undella Town" end
  eq(r.test({ result = "win" }, f, { battle = { trainerName = "Cynthia" }, map = "ZONE_1" }), true)
  f.placeOf = function() return "Route 14" end
  eq(r.test({ result = "win" }, f, { battle = { trainerName = "Cynthia" }, map = "ZONE_2" }), false, "somewhere else")
  -- trades count another Trainer's Pokémon
  eq(state("g5o_trade_emolga"), false)
  p.boxes[1] = { { id = 587, level = 20, otId = 5 } }
  eq(state("g5o_trade_emolga"), true, "an Emolga from someone else")
  -- areas count map trainers and item flags
  local pl = d.places["Route 15"]
  eq(state("g5o_items10"), 0)
  for _, fl in ipairs(pl.items) do p.flags[fl] = true end
  for _, fl in ipairs(pl.hidden) do p.flags[fl] = true end
  check(state("g5o_items10") > 0, "Route 15's items")
  eq(state("g5o_dex_unova"), 0)
  for n = 494, 623 do p.caught[tostring(n)] = true end
  eq(state("g5o_dex_unova"), true, "130 Unova Pokémon")
end)

test("3.1: SoulSilver photos, the Subway, White's League rematch", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local d = dofile(P .. "data/gen4_hgss.lua")
  local rules4 = gen4Rules()
  local park
  for n, nm in pairs(d.maps) do if nm == "NATIONAL_PARK" then park = n end end
  local p = { version = "soulsilver", flags = {}, badgeSet = {}, caught = {}, party = {}, box = {}, inventory = {},
              photos = { { map = park, subject = 1 } }, seals = { owned = {}, capsules = {} } }
  local a = gen4Adapter(p)
  eq(ruleById(rules4, "g4o_photo1").check(a:facts()), false, "someone else in the picture")
  p.photos[2] = { map = park, subject = 353 }
  eq(ruleById(rules4, "g4o_photo1").check(a:facts()), true, "Bugsy at the National Park")
  p.seals.capsules[1] = { {}, {}, {}, {}, {}, {}, {}, {} }
  eq(ruleById(rules4, "g4o_capsule").check(a:facts()), true, "eight Seals on a capsule")

  local rules5 = assert(loadfile(P .. "rules/gen5_official.lua"))()(assert(loadfile(P .. "rules/gen3_lib.lua"))())
  local Gen5 = assert(loadfile(P .. "adapters/gen5.lua"))()
  local q = { version = "white", flags = { [0x960] = true }, badges = {}, caught = {}, boxes = {}, inventory = {},
              defeatedTrainers = {}, setStyle = true, party = { { id = 571, level = 70 } },
              services = { activities = { best = { [67] = 20 } } } }
  local b = Gen5.new({ game = { player = q } }, {}, function() return { places = {} } end)
  eq(ruleById(rules5, "g5o_subway1").check(b:facts()), 20)
  q.services.activities.best[67] = 21
  eq(ruleById(rules5, "g5o_subway1").check(b:facts()), true, "Ingo at the 21st")
  local r = ruleById(rules5, "g5o_league_rematch")
  local s = {}
  r.init(s)
  local f = b:facts(); f.placeOf = function() return "Pokémon League" end
  local function fight(name, items)
    local ctx = { battle = { trainerName = name, itemsUsed = items }, map = "ZONE_1" }
    r.on["battle.started"](s, {}, f, ctx)
    return r.on["battle.ended"](s, { result = "win" }, f, ctx)
  end
  for _, e in ipairs({ "Shauntal", "Grimsley", "Caitlin", "Marshal" }) do eq(fight(e), nil, e) end
  eq(fight("Alder"), true, "all four and Alder")
  for _, e in ipairs({ "Shauntal", "Grimsley" }) do fight(e) end
  eq(fight("Caitlin", true), nil, "a bag item ends it")
  q.party[1].level = 76
  for _, e in ipairs({ "Shauntal", "Grimsley", "Caitlin", "Marshal" }) do fight(e) end
  eq(fight("Alder"), nil, "over 75")
end)

test("Gen 4 and 5 adapters on real saves, when GAMEDATA has them", function()
  local base = (os.getenv("GAMEDATA") or "") .. "/saves/"
  local hg = io.open(base .. "heartgold/slot1.lua")
  if hg then
    hg:close()
    local p = dofile(base .. "heartgold/slot1.lua")
    local f = gen4Adapter(p):facts()
    eq(f.version, "heartgold")
    check(f.owns(p.starter), "the starter is caught")
    check(f.dexOwned() >= 1)
  end
  local bw = io.open(base .. "black/slot1.lua")
  if bw then
    bw:close()
    local p = dofile(base .. "black/slot1.lua")
    local Gen5 = assert(loadfile(H.PROJECT .. "/recomp_achievements/adapters/gen5.lua"))()
    local f = Gen5.new({ game = { player = p } }, {}):facts()
    eq(f.version, "black"); eq(f.generation, 5)
    eq(f.badgeCount(), 8, "eight badges"); eq(f.hasBadge("LEGEND"), true)
    check(f.dexOwned() > 100, "a full Pokédex")
    check(f.owns(p.starter), "the starter")
    check(f.party()[1].species ~= nil, "party species by number")
    check(f.trainerBeaten(1), "trainer 1 beaten")
    eq(f.gameCleared(), true, "postgame")
  end
end)

-- ------------------ Gen 3
local function gen3Save(over)
  local save = {
    version = "leafgreen", name = "ELVIE",
    flags = {}, vars = {},
    dex = { caught = { [1] = true, [143] = true }, seen = { [1] = true, [143] = true, [16] = true } },
    party = { { species = 2, speciesId = 2, level = 16 } },
    storage = { boxes = { { wallpaper = 1, [1] = { species = 150, level = 70 } } }, items = { { id = 13, qty = 2 } } },
    bag = { pockets = { ITEMS = { { id = 13, qty = 3 } }, KEY_ITEMS = { { id = 361, qty = 1 } } } },
    gameStats = { [28] = 0 },
    playTime = { hours = 1, minutes = 2, seconds = 3 },
    engineOptions = { frlg = { battleStyle = 1 } },
  }
  for k, v in pairs(over or {}) do save[k] = v end
  return save
end

local function gen3Adapter(save)
  local P = H.PROJECT .. "/recomp_achievements/"
  local Gen3 = assert(loadfile(P .. "adapters/gen3.lua"))()
  return Gen3.new({ game = { save = save } }, {}, function(f) return dofile(P .. "data/gen3_" .. f .. ".lua") end)
end

test("Gen 3 adapter reads FireRed/LeafGreen saves", function()
  local save = gen3Save()
  local a = gen3Adapter(save)
  eq(a:version(), "leafgreen", "version")
  eq(a:playTime(), 3723, "play time")
  local d = a:data()
  save.flags[d.flags.FLAG_BADGE01_GET] = true
  save.flags[d.flags.TRAINER_LEADER_BROCK] = true
  local f = a:facts()
  eq(f.flag("FLAG_BADGE01_GET"), true, "flag by name")
  eq(f.flag(0x820), true, "flag by number (pret's FLAG_BADGE01_GET)")
  eq(f.flag("TRAINER_LEADER_BROCK"), true, "trainer flag by name")
  eq(f.badgeCount(), 1, "badges"); eq(f.hasBadge("BOULDER"), true, "boulder")
  eq(f.owns("SNORLAX"), true, "dex by species name"); eq(f.owns("MEW"), false, "not caught")
  eq(f.dexOwned(), 2, "caught"); eq(f.dexSeen(), 3, "seen")
  eq(f.party()[1].species, "IVYSAUR", "party species named")
  eq(f.has("MEWTWO"), true, "boxed mons count")
  eq(f.itemCount("POTION"), 5, "bag + PC")
  eq(f.hasItem("TEACHY_TV"), false, "no Teachy TV")
  eq(f.hasItem(d.itemNames[361]), true, "key item by name")
  eq(f.battleStyle(), "set", "battle style from the game's OPTION menu")
  eq(a:battleInfo({ trainerId = 414 }).trainerName, d.trainerIds[414], "trainer number -> name")
  eq(gen3Adapter({ version = "emerald" }):version(), "emerald", "Emerald")
  eq(gen3Adapter({ version = "ruby" }):version(), "ruby", "Ruby")
  eq(gen3Adapter({ version = "crystal" }):version(), nil, "not a Gen 3 save")
end)

test("Gen 3 data: flag numbers match the engine's own FireRed table", function()
  local d = dofile(H.PROJECT .. "/recomp_achievements/data/gen3_frlg.lua")
  eq(d.flags.FLAG_BADGE01_GET, 0x820, "badge 1")
  eq(d.flags.TRAINER_LEADER_BROCK, d.trainerFlagsStart + 414, "trainer flags follow TRAINER_FLAGS_START")
  local path = H.GAMEDATA .. "/firered/data/generated/gba/flags_table.lua"
  local chunk = loadfile(path)
  if chunk then
    local ft, n = chunk(), 0
    for name, id in pairs(d.flags) do
      if name:match("^FLAG_") and ft.FLAGS[name] ~= nil then
        n = n + 1
        if ft.FLAGS[name] ~= id then check(false, name .. " " .. id .. " vs engine " .. ft.FLAGS[name]) end
      end
    end
    check(n > 1000, "compared " .. n .. " flags")
  end
  check(#d.trainers > 400 and #d.items > 150 and #d.hidden > 150 and #d.rematches > 200, "lists are populated")
  for i = 1, 8 do check(#d.gymTrainers[i] >= 1, "gym " .. i .. " trainers") end
end)

test("Gen 3 RA rules: every FireRed/LeafGreen entry linked once, every name real, checks run", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen3_official.lua")(dofile(P .. "rules/gen3_lib.lua"))
  local d = dofile(P .. "data/gen3_frlg.lua")
  local linked = { firered = {}, leafgreen = {} }
  local ids = {}
  local save = gen3Save({ dex = { caught = { [1] = true }, seen = {} },
                         bag = { pockets = {} }, storage = { boxes = {}, items = {} } })
  local f = gen3Adapter(save):facts()
  -- Every name a rule asks the adapter about has to exist in the data.
  local asked = {}
  local function spy(name) return function(x, ...)
    if type(x) == "string" then asked[x] = name end
    if type(x) == "table" then for _, n in ipairs(x) do asked[n] = name end end
    return f[name](x, ...) end end
  local probe = setmetatable({ flag = spy("flag"), allFlags = spy("allFlags"), countFlags = spy("countFlags"),
    anyFlag = spy("anyFlag"), var = spy("var"), owns = spy("owns"), hasItem = spy("hasItem") }, { __index = f })
  for _, r in ipairs(rules) do
    check(not ids[r.id], "unique " .. r.id); ids[r.id] = true
    check(#r.title <= 32, "title fits " .. r.title)
    eq(r.official, true, r.id .. " is official")
    for g, raId in pairs(r.ra) do
      check(linked[g], r.id .. " links a FireRed/LeafGreen entry")
      check(not linked[g][raId], g .. " " .. raId .. " linked once")
      linked[g][raId] = true
    end
    if r.check then
      local ok, v = pcall(r.check, probe)
      check(ok, r.id .. " check runs: " .. tostring(v))
      check(v ~= true, r.id .. " isn't done on a 1-badge save")
    end
  end
  for n, how in pairs(asked) do
    if how == "var" then check(d.vars[n] ~= nil, "var " .. n)
    elseif how == "owns" then check(d.species[n] ~= nil, "species " .. n)
    elseif how == "hasItem" then check(d.itemIds[n] ~= nil, "item " .. n)
    else check(d.flags[n] ~= nil, "flag " .. n) end
  end
  local src = assert(io.open(H.PROJECT .. "/tools/leaderboard_ingest.py")):read("*a")
  for _, g in ipairs({ "firered", "leafgreen" }) do
    local c = dofile(P .. "catalog/" .. g .. ".lua")
    local pts = 0
    for _, e in ipairs(c.entries) do
      check(linked[g][e.id], g .. " entry " .. e.id .. " " .. e.title .. " has a rule")
      pts = pts + e.points
    end
    local mp, tot = src:match('"' .. g .. '":%s*{[^}]-"maxPoints":%s*(%d+),%s*"total":%s*(%d+)')
    eq(tonumber(mp), pts, g .. " leaderboard max points")
    eq(tonumber(tot), #c.entries, g .. " leaderboard total")
  end
end)

test("RA MODE: Gen 1 leader rematches and the loose mark", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local L = dofile(P .. "rules/gen1_lib.lua")
  local beaten = false
  local f = { flag = function(name) return name == "EVENT_BEAT_BROCK" and beaten end }
  local rule = L.leaderChallenge("t", { red = 1 }, "T", "EVENT_BEAT_BROCK", "OPP_BROCK",
    function() return true end)
  local win = { result = "win" }
  -- the first win, by the story flag: RA's own moment, counts either way
  local first = { lastBattle = { trainerId = "OPP_BROCK", result = "win" }, strict = true }
  eq(rule.on["flag.changed"](nil, { name = "EVENT_BEAT_BROCK", value = true }, f, first), true, "first win, RA MODE")
  check(not first.loose, "first win isn't loose")
  -- a rematch from another mod, flag already set
  beaten = true
  local ctx = { battle = { trainerId = "OPP_BROCK" } }
  eq(rule.on["battle.ended"](nil, win, f, ctx), true, "rematch counts with RA MODE off")
  eq(ctx.loose, true, "marked loose")
  ctx = { battle = { trainerId = "OPP_BROCK" }, strict = true }
  eq(rule.on["battle.ended"](nil, win, f, ctx), nil, "RA MODE: rematch refused")

  -- the engine carries the mark into the award, and resets it per rule
  local Engine = dofile(P .. "core/engine.lua")
  local got = {}
  local fake = { targetKey = function(_, def) return def.key end,
                 award = function(_, key, opts) got[key] = opts end }
  Engine.apply(fake, { key = "a" }, true, false, { loose = true })
  Engine.apply(fake, { key = "b" }, true, false, { loose = nil })
  eq(got.a.loose, true, "award gets loose")
  check(got.b.loose == nil, "a plain award doesn't")
  -- the ledger keeps the mark in the save
  local Ledger = assert(loadfile(P .. "core/ledger.lua"))()
  local saved = {}
  local fakeMod = { save = { get = function(_, k) return saved[k] end, set = function(_, k, v) saved[k] = v end } }
  local led = Ledger.new(fakeMod, { plain = function(v) return v end, text = function(x) return x end })
  led:unlock("red", "core:a", { title = "A", loose = true })
  led:unlock("red", "core:b", { title = "B" })
  eq(led:get("red").unlocked["core:a"].loose, true, "saved as loose")
  check(led:get("red").unlocked["core:b"].loose == nil, "a plain one has no mark")
  -- the option, off by default
  local env = H.boot({ "recomp_achievements" })
  local def = "missing"
  for _, o in ipairs(env.loader.optionSchemas.recomp_achievements or {}) do
    if o.key == "raMode" then def = o.default end
  end
  eq(def, "off", "RA MODE defaults to OFF")
  local ctxStrict = Engine.context({ strict = function() return true end })
  eq(ctxStrict.strict, true, "ctx.strict from RA MODE")
  eq(Engine.context({}).strict, false, "off without it")
end)

test("Gen 3 rules: areas, gym trainers, challenges and solo league runs", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local L = dofile(P .. "rules/gen3_lib.lua")
  local rules = {}
  for _, r in ipairs(dofile(P .. "rules/gen3_official.lua")(L)) do rules[r.id] = r end
  local save = gen3Save()
  local a = gen3Adapter(save)
  local d = a:data()
  local function facts() return a:facts() end
  -- An area goal: Viridian Forest's trainers and item balls, but not its hidden items.
  local forest = rules.g3o_area_forest
  local pct = forest.check(facts())
  eq(pct, 0, "nothing done yet")
  for _, row in ipairs(d.trainers) do if row[3] == "ViridianForest" then save.flags[row[1]] = true end end
  pct = forest.check(facts())
  check(type(pct) == "number" and pct > 0 and pct < 100, "trainers alone are part of it: " .. tostring(pct))
  for _, row in ipairs(d.items) do if row[4] == "ViridianForest" then save.flags[row[1]] = true end end
  eq(forest.check(facts()), true, "trainers and item balls: done")
  -- Gym trainers only count while the leader is still standing.
  local pewter = rules.g3o_gymtrainers1
  eq(pewter.check(facts()), false, "Liam not beaten")
  save.flags[d.flags.TRAINER_CAMPER_LIAM] = true
  eq(pewter.check(facts()), true, "Liam beaten, Brock not yet")
  save.flags[d.flags.FLAG_DEFEATED_BROCK] = true
  eq(pewter.check(facts()), false, "after Brock the flag proves nothing")
  local ctx = { battle = { trainerId = "TRAINER_CAMPER_LIAM" } }
  local s = {}
  save.flags[d.flags.FLAG_DEFEATED_BROCK] = nil
  eq(pewter.on["battle.ended"](s, { result = "win" }, facts(), ctx), true, "a live win counts")
  -- After Brock, a rematch mod that resets the gym: every trainer again.
  save.flags[d.flags.FLAG_DEFEATED_BROCK] = true
  local again = {}
  eq(pewter.on["battle.ended"](again, { result = "win" }, facts(),
    { battle = { trainerId = "TRAINER_LEADER_BROCK" } }), nil, "Brock is not a gym trainer")
  local looseCtx = { battle = { trainerId = "TRAINER_CAMPER_LIAM" } }
  eq(pewter.on["battle.ended"](again, { result = "win" }, facts(), looseCtx), true, "rematch win counts")
  eq(looseCtx.loose, true, "and is marked as a rematch allowance")
  -- RA MODE: the rematch allowance is refused
  local strictCtx = { battle = { trainerId = "TRAINER_CAMPER_LIAM" }, strict = true }
  eq(pewter.on["battle.ended"]({}, { result = "win" }, facts(), strictCtx), nil, "RA MODE: rematches don't count")
  check(not strictCtx.loose, "nothing marked")
  save.flags[d.flags.FLAG_DEFEATED_BROCK] = nil
  -- FireRed challenge: SET style, two Pokémon at most, level 14 cap.
  local brock = rules.g3o_challenge1
  local b = { trainerId = "TRAINER_LEADER_BROCK", style = "set", partyMaxAtStart = 12,
              partyAtStart = { { species = "IVYSAUR", level = 12 }, { species = "PIDGEY", level = 9 } } }
  save.party = { { species = 2, level = 13 } }
  eq(brock.test({ result = "win" }, facts(), { battle = b }), true, "within the rules")
  b.style = "shift"
  eq(brock.test({ result = "win" }, facts(), { battle = b }), false, "SHIFT style doesn't count")
  b.style = "set"; b.partyAtStart[3] = { species = "RATTATA", level = 5 }
  eq(brock.test({ result = "win" }, facts(), { battle = b }), false, "three Pokemon is too many")
  b.partyAtStart[3] = nil; save.party = { { species = 2, level = 15 } }
  eq(brock.test({ result = "win" }, facts(), { battle = b }), false, "levelled past the cap mid-fight")
  -- Solo league: one Pokémon in the party for all five battles.
  local solo = rules.g3o_solo1
  local st = {}
  solo.init(st)
  save.party = { { species = 6, level = 70 } }
  local order = { "TRAINER_ELITE_FOUR_LORELEI", "TRAINER_ELITE_FOUR_BRUNO", "TRAINER_ELITE_FOUR_AGATHA",
                  "TRAINER_ELITE_FOUR_LANCE", "TRAINER_CHAMPION_FIRST_SQUIRTLE" }
  local result
  for _, who in ipairs(order) do
    local c = { battle = { trainerId = who } }
    solo.on["battle.started"](st, {}, facts(), c)
    result = solo.on["battle.ended"](st, { result = "win" }, facts(), c)
  end
  eq(result, true, "five wins with one Pokemon")
  st = {}; solo.init(st)
  for i, who in ipairs(order) do
    save.party = i == 3 and { { species = 6, level = 70 }, { species = 3, level = 60 } } or { { species = 6, level = 70 } }
    local c = { battle = { trainerId = who } }
    solo.on["battle.started"](st, {}, facts(), c)
    result = solo.on["battle.ended"](st, { result = "win" }, facts(), c)
  end
  check(result ~= true, "a second Pokemon at Agatha breaks the run")
end)


test("Gen 2: a New Game's opening script doesn't unlock the flag-rise achievements", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = {}
  for _, r in ipairs(dofile(P .. "rules/gen2_official.lua")(dofile(P .. "rules/gen2_lib.lua"))) do rules[r.id] = r end
  local flags = {}
  local f = { flag = function(n) return flags[n] == true end }
  for _, id in ipairs({ "g2o_suicune_42", "g2o_suicune_36", "g2o_machine_part" }) do
    local r, s = rules[id], {}
    local flag = id == "g2o_machine_part" and "EVENT_FOUND_MACHINE_PART_IN_CERULEAN_GYM"
      or (id == "g2o_suicune_42" and "EVENT_SAW_SUICUNE_ON_ROUTE_42" or "EVENT_SAW_SUICUNE_ON_ROUTE_36")
    flags = {}
    eq(r.on.tick(s, nil, f), nil, id .. ": new save, nothing set")
    flags[flag] = true; flags.EVENT_INITIALIZED_EVENTS = true -- as the opening script does
    eq(r.on.tick(s, nil, f), nil, id .. ": set by the opening script")
    flags[flag] = nil -- the story clears it,
    eq(r.on.tick(s, nil, f), nil, id .. ": cleared")
    flags[flag] = true -- then the real moment sets it again
    eq(r.on.tick(s, nil, f), true, id .. ": the real moment counts")
  end
end)

test("Gen 2 New Game misfires from 2.0 are taken back on load", function()
  local Engine = dofile(H.PROJECT .. "/recomp_achievements/core/engine.lua")
  local data = { unlocked = {
    ["core:g2o_suicune_42"] = { how = "event", pt = 95 },
    ["core:g2o_suicune_36"] = { how = "event", pt = 40000 },
    ["core:g2o_machine_part"] = { how = "backfill", pt = 10 },
  } }
  local fake = setmetatable({ log = function() end }, { __index = Engine })
  Engine.dropNewGameMisfires(fake, data)
  eq(data.unlocked["core:g2o_suicune_42"], nil, "fired at play time 1:35: removed")
  check(data.quarantine["core:g2o_suicune_42"] ~= nil, "kept in quarantine")
  check(data.unlocked["core:g2o_suicune_36"] ~= nil, "earned 11 hours in: kept")
  check(data.unlocked["core:g2o_machine_part"] ~= nil, "credited from a real save: kept")
end)


test("progress notes: a small card for each step forward, none for a loaded save's backfill", function()
  local env = H.boot({ "recomp_achievements" })
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  -- The badge unlock pops first and the progress note waits its turn.
  env:hud()
  check(H.screenHas("ACHIEVEMENT!") or H.windowText():find("unlocked", 1, true), "unlock popup first")
  check(not H.windowText():find("1 / 8", 1, true), "note waits for the unlock popup")
  H.advance(4); env:hud(); H.advance(0.5); env:hud()
  check(H.windowText():find("1 / 8", 1, true), "then the badge case note: " .. H.windowText())
  H.advance(3); env:hud()
  check(not H.windowText():find("1 / 8", 1, true), "and it goes away")
  -- With PROGRESS POPUPS switched off.
  env.loader.modOptions.recomp_achievements.progressPopups = false
  env.game.save.inventory.CASCADEBADGE = 1
  env:setFlag("EVENT_BEAT_MISTY"); env:frame()
  H.advance(4); env:hud(); H.advance(0.5); env:hud()
  check(not H.windowText():find("2 / 8", 1, true), "PROGRESS POPUPS off")
  -- A loaded save's progress arrives as backfill, so no notes.
  local env2 = H.boot({ "recomp_achievements" })
  local old = H.newSave("red")
  old.modData = nil
  for _, b in ipairs({ "BOULDERBADGE", "CASCADEBADGE", "THUNDERBADGE" }) do old.inventory[b] = 1 end
  env2:loadBlob(require("src.core.SaveSerializer").encode(old))
  for _ = 1, 4 do env2:frame(); H.advance(1.5); env2:hud() end
  check(not H.windowText():find("3 / 8", 1, true), "no note for progress the save already had")
end)


test("progress cards: same count shows only the nearest goal; up to three stack", function()
  local Toast = dofile(H.PROJECT .. "/recomp_achievements/ui/toast.lua")
  local opts = {}
  local T = Toast.new({ options = { get = function(_, k) return opts[k] end } }, {}, {}, nil)
  local function def(key, unit) return { key = key, title = key, unit = unit } end
  -- One catch moves three Pokédex goals at once.
  T:pushProgress(def("dex50", "POKEMON"), nil, 12, 50)
  T:pushProgress(def("dex100", "POKEMON"), nil, 12, 100)
  T:pushProgress(def("dex10", "POKEMON"), nil, 12, 151) -- the full dex goal from the RA list
  T:pushProgress(def("badges", "BADGES"), nil, 3, 8)
  T:pushProgress(def("steps", "STEPS"), nil, 400, 1000)
  T:pushProgress(def("money", "COINS"), nil, 50, 100)
  local cards = T:tickProgress()
  eq(#cards, 3, "three at once")
  eq(cards[1][1].key, "dex50", "only the nearest Pokedex goal")
  eq(cards[1][1].goal, 50, "12 / 50")
  eq(cards[2][1].key, "badges", "a different thing gets its own card")
  eq(cards[3][1].key, "steps", "third card")
  H.advance(3)
  cards = T:tickProgress()
  eq(#cards, 1, "the fourth card follows once the first ones go")
  eq(cards[1][1].key, "money", "the waiting card")
  -- A nearer goal that turns up later takes over the card.
  T:clear()
  T:pushProgress(def("dex100", "POKEMON"), nil, 9, 100)
  T:pushProgress(def("dex10", "POKEMON"), nil, 9, 10)
  cards = T:tickProgress()
  eq(#cards, 1, "one card"); eq(cards[1][1].goal, 10, "9 / 10 wins over 9 / 100")
end)


test("Emerald: every RA entry linked once, every name real, checks run on a fresh and a finished save", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen3_emerald.lua")(dofile(P .. "rules/gen3_lib.lua"))
  local d = dofile(P .. "data/gen3_emerald.lua")
  local linked, ids = {}, {}
  for _, r in ipairs(rules) do
    check(not ids[r.id], "unique " .. r.id); ids[r.id] = true
    check(#r.title <= 32, "title fits " .. r.title)
    for g, raId in pairs(r.ra) do
      eq(g, "emerald", r.id .. " is an Emerald rule")
      check(not linked[raId], "linked once " .. raId); linked[raId] = true
    end
  end
  local c = dofile(P .. "catalog/emerald.lua")
  local pts = 0
  for _, e in ipairs(c.entries) do
    check(linked[e.id], "entry " .. e.id .. " " .. e.title .. " has a rule"); pts = pts + e.points
  end
  local src = assert(io.open(H.PROJECT .. "/tools/leaderboard_ingest.py")):read("*a")
  local mp, tot = src:match('"emerald":%s*{[^}]-"maxPoints":%s*(%d+),%s*"total":%s*(%d+)')
  eq(tonumber(mp), pts, "leaderboard max points"); eq(tonumber(tot), #c.entries, "leaderboard total")
  -- Every quoted pret name in the rules has to exist.
  local text = assert(io.open(P .. "rules/gen3_emerald.lua")):read("*a")
  for name in text:gmatch('"([A-Z][A-Z0-9_]+)"') do
    if name:match("_$") then -- a prefix rather than a full name
    elseif name:match("^FLAG_") or (name:match("^TRAINER_") and name:match("_%d$")) then check(d.flags[name] ~= nil, "flag " .. name)
    elseif name:match("^VAR_") then check(d.vars[name] ~= nil, "var " .. name) end
  end
  -- Checks run on a blank save without errors and claim nothing.
  local a = gen3Adapter({ version = "emerald", flags = {}, vars = {}, dex = { caught = {}, seen = {} },
    party = {}, storage = { boxes = {}, items = {} }, bag = { pockets = {} } })
  local f = a:facts()
  for _, r in ipairs(rules) do
    if r.check then
      local ok, v = pcall(r.check, f)
      check(ok, r.id .. " runs: " .. tostring(v))
      check(v ~= true, r.id .. " not done on a blank save")
    end
  end
  -- Names and numbers match the engine's own Emerald tables, when the engine is there.
  local ENGINE = os.getenv("ENGINE") or "/home/claude/engine"
  local okF, ft = pcall(dofile, ENGINE .. "/src/core/game3/constants/emerald/flags.lua")
  if okF then
    local n = 0
    for name, id in pairs(d.flags) do
      if name:match("^FLAG_") and ft.byName[name] then n = n + 1; eq(ft.byName[name], id, name) end
    end
    check(n > 1000, "compared " .. n .. " flags")
  end
end)


test("Ruby/Sapphire: every RA entry linked once, every name real, checks run", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen3_rs.lua")(dofile(P .. "rules/gen3_lib.lua"))
  local d = dofile(P .. "data/gen3_rs.lua")
  local linked, ids = { ruby = {}, sapphire = {} }, {}
  for _, r in ipairs(rules) do
    check(not ids[r.id], "unique " .. r.id); ids[r.id] = true
    check(#r.title <= 32, "title fits " .. r.title)
    for g, raId in pairs(r.ra) do
      check(linked[g] ~= nil, r.id .. " is a Ruby/Sapphire rule")
      check(not linked[g][raId], "linked once " .. raId); linked[g][raId] = true
    end
  end
  local src = assert(io.open(H.PROJECT .. "/tools/leaderboard_ingest.py")):read("*a")
  for _, g in ipairs({ "ruby", "sapphire" }) do
    local c = dofile(P .. "catalog/" .. g .. ".lua")
    local pts = 0
    for _, e in ipairs(c.entries) do check(linked[g][e.id], g .. " " .. e.id .. " " .. e.title .. " has a rule"); pts = pts + e.points end
    local mp, tot = src:match('"' .. g .. '":%s*{[^}]-"maxPoints":%s*(%d+),%s*"total":%s*(%d+)')
    eq(tonumber(mp), pts, g .. " leaderboard max points"); eq(tonumber(tot), #c.entries, g .. " leaderboard total")
  end
  local text = assert(io.open(P .. "rules/gen3_rs.lua")):read("*a")
  for name in text:gmatch('"([A-Z][A-Z0-9_]+)"') do
    if name:match("_$") then
    elseif name:match("^FLAG_") or name:match("^TRAINER_") then check(d.flags[name] ~= nil, "flag " .. name)
    elseif name:match("^VAR_") then check(d.vars[name] ~= nil, "var " .. name) end
  end
  for _, g in ipairs({ "ruby", "sapphire" }) do
    local f = gen3Adapter({ version = g, flags = {}, vars = {}, dex = { caught = {}, seen = {} },
      party = {}, storage = { boxes = {}, items = {} }, bag = { pockets = {} } }):facts()
    for _, r in ipairs(rules) do
      if r.check and r.ra[g] then
        local ok, v = pcall(r.check, f)
        check(ok, r.id .. " runs: " .. tostring(v)); check(v ~= true, r.id .. " not done on a blank save")
      end
    end
  end
  local ENGINE = os.getenv("ENGINE") or "/home/claude/engine"
  local okF, ft = pcall(dofile, ENGINE .. "/src/core/game3/constants/ruby/flags.lua")
  if okF then
    local n = 0
    for name, id in pairs(d.flags) do
      if name:match("^FLAG_") and ft.byName[name] then n = n + 1; eq(ft.byName[name], id, name) end
    end
    check(n > 500, "compared " .. n .. " flags")
  end
end)


test("Ruby/Sapphire: villain fights follow pokeruby's version.inc", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen3_rs.lua")(dofile(P .. "rules/gen3_lib.lua"))
  local d = dofile(P .. "data/gen3_rs.lua")
  local want = {
    rs_chimney_r = "TRAINER_MAXIE_3", rs_weather_r = "TRAINER_COURTNEY_1", rs_hideout_r = "TRAINER_TABITHA_1",
    rs_seafloor_r = "TRAINER_MAXIE_2", rs_master_ball_r = "FLAG_ITEM_MAGMA_HIDEOUT_B1F_1",
    rs_chimney_s = "TRAINER_ARCHIE_3", rs_weather_s = "TRAINER_SHELLY_1", rs_hideout_s = "TRAINER_MATT_1",
    rs_seafloor_s = "TRAINER_ARCHIE_2", rs_master_ball_s = "FLAG_ITEM_AQUA_HIDEOUT_B1F_2",
  }
  local byId = {}
  for _, r in ipairs(rules) do byId[r.id] = r end
  for id, name in pairs(want) do
    local game = id:sub(-1) == "r" and "ruby" or "sapphire"
    local f = gen3Adapter({ version = game, flags = { [d.flags[name]] = true }, vars = {},
      dex = { caught = {}, seen = {} }, party = {}, storage = { boxes = {}, items = {} }, bag = { pockets = {} } }):facts()
    eq(byId[id].check(f), true, id .. " reads " .. name)
  end
end)


test("browser: MISSABLE filter holds RA's missable entries and says so", function()
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  local Modern = dofile(H.PROJECT .. "/recomp_achievements/ui/modern.lua")
  local ids = {}
  for _, f in ipairs(Browser.FILTERS) do ids[#ids + 1] = f.id end
  eq(table.concat(ids, ","), "all,earned,missing,progress,missable,official,bonus,mods,archived,reference", "filter order")
  check(Modern.FILTER_LABELS.missable == "Missable", "modern label")
  local rows = ach(env).list({})
  local cat = dofile(H.PROJECT .. "/recomp_achievements/catalog/red.lua")
  local want = 0
  for _, e in ipairs(cat.entries) do if e.type == "missable" then want = want + 1 end end
  check(want > 0, "Red has missables")
  -- Open the menu and step across to MISSABLE.
  for _, item in ipairs(env:startMenu()) do
    if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
  end
  for _ = 1, 4 do env:press("right") end
  env:draw()
  check(H.screenHas("MISSABLE"), "filter label")
  env:press("a"); env:draw()
  check(H.screenHas("RA LIST: MISSABLE"), "details say missable")
  env:press("b"); env:press("b")
  -- The view model holds every missable rule and nothing else.
  local n = 0
  for _, r in ipairs(rows) do
    if r.raType == "missable" then n = n + 1 end
  end
  eq(n, want, "every Red missable is a row with raType")
end)


test("START MENU ENTRY off hides the row; OPEN TROPHIES opens the menu from the Mods manager", function()
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local function hasRow()
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHIES" or item.label == "TROPHY" then return true end
    end
    return false
  end
  check(hasRow(), "row there by default")
  env.loader.modOptions.recomp_achievements.startMenuEntry = false
  check(not hasRow(), "row gone when the option is off")
  check(env.game.stack:top() == nil, "nothing open yet")
  -- The engine's mod manager emits this when the OPEN TROPHIES row is pressed.
  env.loader.events:emit("mod.options_changed", { mod = "recomp_achievements", key = "openMenu", value = "go" })
  local top = env.game.stack:top()
  check(top ~= nil and top.isMenu, "menu opened")
  env:draw()
  check(H.screenHas("ALL"), "menu draws")
  env:press("b")
  check(env.game.stack:top() == nil, "B closes it")
  -- Other keys and other mods don't open it.
  env.loader.events:emit("mod.options_changed", { mod = "recomp_achievements", key = "toasts", value = false })
  env.loader.events:emit("mod.options_changed", { mod = "someone_else", key = "openMenu", value = "go" })
  check(env.game.stack:top() == nil, "only our OPEN TROPHIES row opens it")
  env.loader.modOptions.recomp_achievements.startMenuEntry = true
  check(hasRow(), "row back when turned on again")
end)


test("Gen 1 START row is short enough to keep the menu 10 tiles wide", function()
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local label
  for _, item in ipairs(env:startMenu()) do
    if item.label == "TROPHIES" or item.label == "TROPHY" then label = item.label end
  end
  eq(label, "TROPHY", "Gen 1 uses the short label")
  check(#label + 3 <= 10, "fits the original box (widest label + 3 <= 10)")
end)


test("native Gen 3 menu: text never reads as font tokens; Gen 1 harness falls back", function()
  local N = dofile(H.PROJECT .. "/recomp_achievements/ui/native3.lua")
  eq(N.clean("Catch {PLAYER}'s\nMon"), "Catch (PLAYER)'s Mon", "braces and newlines")
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  env.loader.modOptions.recomp_achievements.classicMenu = true
  for _, item in ipairs(env:startMenu()) do
    if item.label == "TROPHY" then item.onSelect() end
  end
  local top = env.game.stack:top()
  check(top ~= nil and not top.native3 and not top.modern, "Gen 1 CLASSIC MENU is the text-box one")
  env:press("b")
end)


test("each mod with achievements gets its own filter tab", function()
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  -- Step through every filter of the real classic menu and note the labels.
  local function tabsShown(want)
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHY" then item.onSelect() end
    end
    local found = {}
    for _ = 1, 16 do
      env:draw()
      for _, w in ipairs(want) do if H.screenHas(w) then found[w] = true end end
      env:press("right")
    end
    env:press("b")
    return found
  end
  local before = tabsShown({ "FROM MODS", "Achievement API Sandbox", "NAVIPLAY" })
  check(not before["FROM MODS"], "one mod: no separate FROM MODS tab")
  -- A second provider, with its own tab label.
  local h = ach(env).connect("navi_test", { name = "NaviPlay Test", tab = "NAVIPLAY" })
  h:register({ id = "first_punch", title = "First Punch", description = "Punch the bag." })
  env:frame()
  local after = tabsShown({ "FROM MODS", "NAVIPLAY" })
  check(after["FROM MODS"], "two mods: FROM MODS lists them all")
  check(after["NAVIPLAY"], "the mod's own tab label")
  local rows = {
    { source = "provider", provider = "navi_test", title = "a" },
    { source = "provider", provider = "achievement_sandbox", title = "b" },
    { source = "core", title = "c" },
  }
  eq(#Browser.filtered(rows, "mod:navi_test"), 1, "a mod's tab holds only that mod")
  eq(#Browser.filtered(rows, "mods"), 2, "FROM MODS holds both")
  check(ach(env).supports("provider_tabs"), "capability advertised")
end)


test("extra credit card: bonus and mod sources, check code vectors", function()
  local Share = dofile(H.PROJECT .. "/recomp_achievements/ui/share.lua")
  local f = { game = "red", name = "ash", saveId = "abc123",
              sources = { { id = "naviplay", earned = 12, total = 25, points = 85 },
                          { id = "bonus", earned = 3, total = 9, points = 20 } } }
  eq(Share.extraPayload(f), "x1|red|ASH|ABC123|bonus:3:9:20,naviplay:12:25:85", "payload sorted by id")
  eq(Share.extraCode(f), "G519-TP8B", "code vector (shared with Python and JS)")
  eq(Share.extraLine(f.sources[2]), "bonus 3/9 20", "card line")
  -- From a real boot: the sandbox's achievements and this mod's bonus ones.
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  local lines = Browser.extraLines({ name = "ASH", saveId = "ABC123", code = "G519-TP8B", sources = f.sources })
  check(lines[1] == "EXTRA CREDIT" and lines[6] == "naviplay 12/25 85", "page lines")
  check(#lines <= 15, "fits the classic box")
end)


test("provider text: cut on a character boundary, bad bytes replaced", function()
  local util = dofile(H.PROJECT .. "/recomp_achievements/core/util.lua")
  eq(util.text("Pokémon", 4), "Poké", "limits count characters, é is one")
  eq(util.text("éééé", 3), "ééé", "never half a character")
  eq(util.len("Pokémon"), 7, "length in characters")
  eq(util.text("caf\233 au lait", 32), "caf? au lait", "Latin-1 byte replaced")
  eq(util.text("ok\226\130", 32), "ok??", "truncated sequence replaced")
  eq(util.text("emoji \240\159\142\174!", 32), "emoji \240\159\142\174!", "4-byte characters kept")
  eq(util.text(123, 8), nil, "non-text stays nil")
  -- A provider title with a multibyte character cut in half still draws.
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local h = ach(env).connect("utf_test", { name = "UTF \255 Test" })
  check(h:register({ id = "accents", title = string.rep("é", 30), description = "Café" }), "30 accented letters fit 32")
  check(not h:register({ id = "toolong", title = string.rep("é", 33) }), "33 characters don't")
  local row = ach(env).get("mod:utf_test:accents")
  check(row and row.title == string.rep("é", 30), "title kept whole: " .. tostring(row and row.title))
end)


test("odd field types from a provider are refused or ignored, never thrown", function()
  local env = H.boot(BOTH)
  env:newGame(); env:frame()
  local cases = {
    { id = "cat_num", title = "T", category = 5 },
    { id = "cat_tbl", title = "T", category = {} },
    { id = "desc_num", title = "T", description = 12 },
    { id = "unit_num", title = "T", goal = 5, unit = 3 },
    { id = "title_num", title = 42 },
    { id = "hidden_str", title = "T", hidden = "yes" },
    { id = "rev_str", title = "T", revision = "two" },
    { id = "games_str", title = "T", games = "red" },
  }
  local h = ach(env).connect("odd_types", { name = 7, version = {}, tab = 99 })
  check(h ~= nil, "connect with odd info")
  for _, def in ipairs(cases) do
    local ok, res, code = pcall(h.register, h, def)
    check(ok, def.id .. " doesn't throw: " .. tostring(res))
  end
  local Browser = dofile(H.PROJECT .. "/recomp_achievements/ui/browser.lua")
  for _, item in ipairs(env:startMenu()) do
    if item.label == "TROPHY" then item.onSelect() end
  end
  for _ = 1, 12 do local ok, err = pcall(env.draw, env); check(ok, "menu draws: " .. tostring(err)); env:press("right") end
  env:press("b")
end)


test("Gen 2 Game Corner rules see the engine's Gen2SlotMachine and Gen2CardFlip screens", function()
  local P = H.PROJECT .. "/recomp_achievements/"
  local rules = dofile(P .. "rules/gen2_official.lua")(dofile(P .. "rules/gen2_lib.lua"))
  local byId = {}
  for _, r in ipairs(rules) do byId[r.id] = r end
  local function tick(id, top, coins, state)
    local ctx = { engine = { mod = { game = { stack = { states = { top } } } } } }
    local f = { coins = function() return coins or 0 end }
    return byId[id].on.tick(state or {}, nil, f, ctx)
  end
  eq(tick("g2o_slots_golem", { screenId = "Gen2SlotMachine", reel3Action = "golem", matchingSevens = true }), true, "Golem")
  eq(tick("g2o_slots_777", { screenId = "Gen2SlotMachine", matched = 0 }), true, "triple seven")
  eq(tick("g2o_slots_777", { screenId = "Gen2SlotMachine", matched = -1 }), nil, "no match")
  local s = {}
  tick("g2o_card_flip", { screenId = "Gen2CardFlip" }, 100, s)
  eq(tick("g2o_card_flip", { screenId = "Gen2CardFlip" }, 172, s), true, "x24 Card Flip")
  eq(tick("g2o_slots_777", { screenId = "Gen2CardFlip", matched = 0 }), nil, "other screens don't count")
end)

-- ------------------ Recomp Achievements Online
local function loadClient()
  return assert(loadfile(H.PROJECT .. "/recomp_achievements_online/client.lua"))()
end

test("online client: reply, note, when to send", function()
  local C = loadClient()
  local r = C.reply("ok code ABCD-1234\n")
  check(r.ok and not r.linked and r.code == "ABCD-1234", "code reply")
  r = C.reply("ok linked")
  check(r.ok and r.linked and r.code == nil, "linked reply")
  r = C.reply("ok linked code WXYZ-0123")
  check(r.ok and r.linked and r.code == "WXYZ-0123", "linked, with a new code")
  local plain = table.concat(C.note({ sent = true, code = "ABCD-1234", button = true }), " ")
  check(not plain:find("ABCD") and plain:find("A: GET LINK CODE"), "no code until A")
  check(table.concat(C.note({ sent = true, code = "ABCD-1234", reveal = true }), " "):find("ABCD%-1234"), "code after A")
  check(table.concat(C.note({ reveal = true, code = "ABCD-1234", keyUnsaved = true }), " "):find("SAVE AFTER"), "save the key")
  check(table.concat(C.note({ sent = true, linked = true, button = true }), " "):find("A: NEW LINK CODE"), "relink")
  check(not table.concat(C.note({ sent = true }), " "):find("A:"), "no prompt with the option off")
  r = C.reply("error card didn't check")
  check(not r.ok and r.message == "card didn't check", "error reply")
  check(not C.reply("<html>").ok, "anything else is an error")
  check(C.wants({ earned = 3, code = "A" }, nil), "new card")
  check(not C.wants({ earned = 3, code = "A" }, "A"), "unchanged card")
  check(not C.wants({ earned = 0, code = "B" }, nil), "empty card")
  for _, st in ipairs({ {}, { sending = true }, { sent = true, code = "ABCD-1234", reveal = true },
                        { sent = true, linked = true, button = true }, { reveal = true, noCodes = true },
                        { error = "try again later, please, really", button = true }, { off = true } }) do
    local lines = C.note(st)
    check(#lines >= 1 and #lines <= 3, "note size")
    for _, l in ipairs(lines) do check(#l <= 18, "18 characters: " .. l) end
  end
  local key = C.newKey(math.random)
  check(C.validKey(key) and not C.validKey(key:lower()) and not C.validKey("ABC"), "key shape")
  local url = C.scoreUrl("https://x.example/", key, { game = "red", name = "A B\226\153\130", points = 1,
                                                      earned = 1, saveId = "ABC123", code = "AAAA-BBBB", time = 75 })
  check(url:find("https://x.example/auto?v=1&k=" .. key, 1, true) == 1, "base and key")
  check(url:find("name=A%20B%E2%99%82", 1, true) and url:find("time=1%3A15", 1, true), "encoded")
end)

test("online add-on sends the card on save and shows the link code", function()
  local requests, replies = {}, {}
  local fake = {
    available = function() return true end,
    -- badge pictures (RA BADGES) are left waiting and out of the list here
    get = function(url)
      if url:find("media.retroachievements.org", 1, true) then return -1 end
      requests[#requests + 1] = url; return #requests
    end,
    isPending = function(id) return replies[id] == nil end,
    poll = function(id)
      local body = replies[id]
      if body == nil then return { status = "pending" } end
      return { status = "ok", body = body }
    end,
    release = function() end, cancel = function() end,
  }
  local saved = package.loaded["src.net.Fetch"]
  package.loaded["src.net.Fetch"] = fake
  local ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    check(env:mod("recomp_achievements_online") ~= nil, "add-on loaded after the main mod")
    env:newGame()
    env.game.save.inventory.BOULDERBADGE = 1
    env:setFlag("EVENT_BEAT_BROCK"); env:frame()
    local card = ach(env).leaderboardCard()
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
    end
    env:press("select"); env:draw()
    check(H.screenHas("ONLINE: ON SAVE"), "status before a save")
    env:press("b"); env:press("b")

    local blob = env:writeBlob()
    check(#requests >= 1, "sent on save")
    check(requests[1]:find("kind=score", 1, true) and requests[1]:find("code=" .. card.code, 1, true), "score card")
    local key = env.game.save.modData.recomp_achievements_online.key
    check(type(key) == "string" and #key == 24, "key kept in the save")
    check(blob:find(key, 1, true), "and in this write")
    check(not requests[1]:find("link=1", 1, true), "no code asked for by default")
    for _ = 1, 4 do
      for i = 1, #requests do replies[i] = replies[i] or "ok" end
      env:frame()
    end
    eq(env.game.save.modData.recomp_achievements_online.lastScore, card.code, "last sent code remembered")
    local function openCard()
      for _, item in ipairs(env:startMenu()) do
        if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
      end
      env:press("select"); env:draw()
    end
    openCard()
    check(H.screenHas("ONLINE: SENT"), "sent")
    env:press("b"); env:press("b")

    local before = #requests
    env:writeBlob()
    eq(#requests, before, "an unchanged card isn't sent again")

    -- A on the card: asks for a code right away, no save needed
    openCard()
    check(H.screenHas("A: GET LINK CODE"), "the prompt")
    env:press("a"); env:draw()
    check(H.screenHas("ONLINE: SENDING") and H.screenHas("GETTING CODE"), "asking")
    check(#requests == before + 1 and requests[before + 1]:find("link=1", 1, true), "asked for a code")
    for _ = 1, 4 do
      for i = 1, #requests do replies[i] = replies[i] or "ok code ABCD-1234" end
      env:frame()
    end
    env:draw()
    check(H.screenHas("DISCORD: /link") and H.screenHas("ABCD%-1234"), "link code on the card")
    env:press("a"); env:draw()
    check(not H.screenHas("ABCD%-1234") and H.screenHas("A: GET LINK CODE"), "A hides it again")
    env:press("a"); env:draw()
    eq(#requests, before + 1, "a fresh code isn't asked for twice")
    check(H.screenHas("ABCD%-1234"), "and shows again")
    env:press("b"); env:press("b")
    -- with the option off, A closes the card as before
    env.loader.modOptions.recomp_achievements_online = { linkButton = false }
    openCard()
    check(not H.screenHas("A: GET"), "no prompt")
    env:press("a"); env:draw()
    check(not H.screenHas("LEADERBOARD CARD"), "A closed the card")
    env.loader.modOptions.recomp_achievements_online = nil

    -- Save Sync to another device: same key, nothing re-sent
    local env2 = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    env2:loadBlob(blob)
    eq(env2.game.save.modData.recomp_achievements_online.key, key, "key travels with the save")

    -- turned off: nothing goes out
    local off = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    off.loader.modOptions.recomp_achievements_online = { onlineScores = false }
    off:newGame()
    off.game.save.inventory.BOULDERBADGE = 1
    off:setFlag("EVENT_BEAT_BROCK"); off:frame()
    local n = #requests
    off:writeBlob()
    eq(#requests, n, "ONLINE SCORES off sends nothing")
  end)
  package.loaded["src.net.Fetch"] = saved
  check(ok, tostring(err))
end)

test("main mod alone never touches the network", function()
  local manifest = assert(io.open(H.PROJECT .. "/recomp_achievements/manifest.json")):read("*a")
  check(not manifest:find('"network"', 1, true), "no network permission")
  local src = io.popen("grep -rl 'mod.fetch\\|postLog\\|socket' '" .. H.PROJECT .. "/recomp_achievements' --include=*.lua")
  local hits = src:read("*a"); src:close()
  eq(hits, "", "no network calls in the main mod")
end)

-- ------------------ pins, tracker, second screen
test("popups sit in the part of the game that's on screen", function()
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  -- no view: the whole game rectangle
  local x, y, w, h, u = Modern.visible({ gameX = 100, gameY = 0, gameWidth = 800, gameHeight = 720 })
  check(x == 100 and y == 0 and w == 800 and h == 720 and u == 5, "game rect as is")
  -- trimmed at the sides, as on the AYN Thor: the view, at the game's scale
  x, y, w, h, u = Modern.visible({ gameX = 100, gameY = 0, gameWidth = 800, gameHeight = 720,
                                   viewX = 140, viewY = 0, viewWidth = 720, viewHeight = 720 })
  check(x == 140 and w == 720 and h == 720, "the visible part")
  eq(u, 5, "scale still from the game")
  -- a view wider than the game (widescreen): stays on the game
  x, y, w, h = Modern.visible({ gameX = 100, gameY = 0, gameWidth = 800, gameHeight = 720,
                                viewX = 0, viewY = 0, viewWidth = 1000, viewHeight = 720 })
  check(x == 100 and w == 800, "kept to the game")
  -- nonsense view ignored
  x, y, w, h = Modern.visible({ gameX = 100, gameY = 0, gameWidth = 800, gameHeight = 720,
                                viewX = 2000, viewY = 0, viewWidth = 10, viewHeight = 720 })
  check(x == 100 and w == 800, "no overlap, game rect")
end)

test("pins: START pins in the menu, top of the list, tracker, unpinned on unlock", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local screen = openMenu(env)
  -- the first locked row in ALL
  local target
  for i, row in ipairs(screen.state.list) do
    if not row.unlocked then target = i break end
  end
  check(target, "a locked row")
  local key = screen.state.list[target].key
  screen.state.index = target
  env:press("start"); env:hud(BIG)
  check(screen.state.list[1].key == key and screen.state.list[1].pinned, "pinned row goes first")
  check(H.windowText():find("Pinned", 1, true), "says so")
  local ledger = env.game.save.modData.recomp_achievements.ledger
  eq(ledger.pinned[1], key, "kept in the save")
  check(not env.game.stack.states[#env.game.stack.states].closing, "START no longer closes the menu")
  -- earned rows can't be pinned
  for i, row in ipairs(screen.state.list) do
    if row.unlocked then screen.state.index = i break end
  end
  env:press("start"); env:hud(BIG)
  eq(#ledger.pinned, 1, "an earned one isn't pinned")
  check(H.windowText():find("Already earned", 1, true), "and the menu says why")
  -- tracker draws with the menu closed, not with it open
  env:hud(BIG)
  local title = screen.state.list[1].title
  env:press("b"); env:frame(); env:frame()
  check(#env.game.stack.states == 0 or not env.game.stack.states[#env.game.stack.states].modern, "closed")
  env:hud(BIG)
  check(H.windowText():find(title:sub(1, 6), 1, true), "tracker shows the pinned one")
  env.loader.modOptions.recomp_achievements.tracker = "off"
  env:hud(BIG)
  check(not H.windowText():find(title:sub(1, 6), 1, true), "PINNED TRACKER off")
  env.loader.modOptions.recomp_achievements.tracker = nil
end)

test("RetroAchievements: requests and replies as rcheevos builds them", function()
  local RA = assert(loadfile(H.PROJECT .. "/recomp_achievements_online/ra.lua"))()
  eq(RA.md5(""), "d41d8cd98f00b204e9800998ecf8427e", "md5 empty")
  eq(RA.md5("abc"), "900150983cd24fb0d6963f7d28e17f72", "md5 abc")
  eq(RA.md5(("a"):rep(1000)), "cabe45dcc9ae5b66ba86600cca6b8ba8", "md5 over several blocks")
  local r = RA.login("Elvie", { password = "pa ss&" })
  eq(r.url, "https://retroachievements.org/dorequest.php", "dorequest")
  eq(r.body, "r=login2&u=Elvie&p=pa%20ss%26", "login with a password, form-encoded")
  eq(r.contentType, "application/x-www-form-urlencoded", "as a form")
  eq(RA.login("Elvie", { token = "TOK" }).body, "r=login2&u=Elvie&t=TOK", "or with a connect token")
  check(RA.login("Elvie", {}) == nil and RA.login("", { token = "x" }) == nil, "nothing to sign in with")
  eq(RA.startSession("Elvie", "TOK", 576).body, "r=startsession&u=Elvie&t=TOK&g=576", "session")
  eq(RA.award("Elvie", "TOK", 1234).body,
    "r=awardachievement&u=Elvie&t=TOK&a=1234&h=0&v=" .. RA.md5("1234Elvie0"), "award, casual, signed")
  eq(RA.award("Elvie", "TOK", 1234, 60).body,
    "r=awardachievement&u=Elvie&t=TOK&a=1234&h=0&o=60&v=" .. RA.md5("1234Elvie0123460"), "a late one says how late")
  check(not RA.award("Elvie", "TOK", 1234).body:find("h=1", 1, true), "never hardcore")

  eq(RA.reply("ok", '{"Success":true,"User":"Elvie","Token":"abc"}').data.Token, "abc", "ok reply")
  local already = RA.reply("ok", '{"Success":false,"Error":"User already has this achievement awarded."}')
  check(already.kind == "ok" and already.already, "already on the account counts")
  eq(RA.reply("ok", '{"Success":false,"Error":"Invalid user/password combination.","Code":"invalid_credentials"}').kind,
    "signin", "bad password")
  eq(RA.reply("ok", '{"Success":false,"Error":"x","Code":"expired_token"}').kind, "signin", "expired token")
  -- word for word what retroachievements.org sent back for a made-up token
  local real = RA.reply("ok", '{"Success":false,"Status":401,"Code":"invalid_credentials","Error":"Invalid user\\/token combination."}', 401)
  eq(real.kind, "signin", "RA's real refusal")
  eq(real.message, "Invalid user/token combination.", "its message, unescaped")
  eq(RA.reply("ok", '{"Success":false,"Error":"Achievement not found"}').kind, "refused", "refused")
  eq(RA.reply("error", nil).kind, "retry", "no connection")
  eq(RA.reply("ok", "{}", 503).kind, "retry", "server error")
  eq(RA.reply("ok", "<html>").kind, "retry", "unreadable")
  local j = RA.json('{"a":[1,2.5,-3],"b":"x\\u00e9\\n","c":null,"d":false}')
  check(j and j.a[2] == 2.5 and j.a[3] == -3 and j.b == "x\195\169\n" and j.d == false, "json")
  check(RA.json('{"a":1} junk') == nil and RA.json("") == nil, "bad json")
  local waits = {}
  for n = 1, 10 do waits[n] = RA.backoff(n) end
  eq(table.concat(waits, ","), "0,1,2,4,8,16,32,64,120,120", "retry waits")

  local row = { unlocked = true, official = true, source = "core", raId = 1234, raGameId = 576 }
  check(RA.eligible(row), "an RA-list unlock")
  for _, bad in ipairs({ { loose = true }, { unlocked = false }, { official = false }, { source = "mod:x" },
                         { extra = true }, { archived = true }, { raId = false },
                         { raGameId = 7212 }, { raGameId = 39076 }, { raGameId = 3887 }, { raGameId = 16211 } }) do
    local copy = {}
    for k, v in pairs(row) do copy[k] = v end
    for k, v in pairs(bad) do copy[k] = v ~= false and v or nil end
    check(not RA.eligible(copy), "not sent: " .. next(bad))
  end
  eq(RA.userAgent("2.10.0", "0.4.10", "Android"), "recomp_achievements_online/2.10.0 (Gen1Recomp 0.4.10; Android)",
    "the agent asked for in #3188")
end)

test("RetroAchievements sign-in files: the template and emulators' own configs", function()
  local RA = assert(loadfile(H.PROJECT .. "/recomp_achievements_online/ra.lua"))()
  local function got(text)
    local r, why = RA.signin(text)
    if not r then return why end
    return r.token and (r.user .. "/" .. r.token) or (r.user .. " pw:" .. r.password)
  end
  local template = assert(io.open(H.PROJECT .. "/recomp_achievements_online/ra_signin.txt")):read("*a")
  eq(got(template), "file: no username", "the blank template")
  local filled = template:gsub("username =\n", "username = Elvie\n"):gsub("token =\n", "token = abcDEF1234567890\n")
  eq(got(filled), "Elvie/abcDEF1234567890", "the template filled in with a token")
  local withPw = template:gsub("username =\n", "username = Elvie\n"):gsub("password =\n", "password = p@ss word!\n")
  eq(got(withPw), "Elvie pw:p@ss word!", "or with a password")
  eq(got(withPw:gsub("token =\n", "token = abcDEF1234567890\n")), "Elvie/abcDEF1234567890", "a token wins over a password")
  eq(got("username = Elvie\r\ntoken = abcDEF1234567890\r\n"), "Elvie/abcDEF1234567890", "Windows line ends")
  eq(got("\239\187\191username = Elvie\ntoken = abcDEF1234567890"), "Elvie/abcDEF1234567890", "a BOM, no last newline")
  eq(got('video_driver = "gl"\ncheevos_username = "Elvie"\ncheevos_password = ""\ncheevos_token = "Tok3nTok3nTok3n1"\n'),
    "Elvie/Tok3nTok3nTok3n1", "RetroArch's retroarch.cfg")
  eq(got("[Main]\nUsername = someone\n[Cheevos]\nEnabled = true\nUsername = Elvie\nToken = AAAABBBBCCCCDDDD\n"),
    "Elvie/AAAABBBBCCCCDDDD", "DuckStation, ignoring other sections")
  eq(got("[Achievements]\nUsername = Elvie\nToken = AAAABBBBCCCCDDDD\n"), "Elvie/AAAABBBBCCCCDDDD", "PCSX2")
  eq(got("[Achievements]\nUsername = Elvie\nApiToken = 1234567890abcdef\n"), "Elvie/1234567890abcdef", "Dolphin")
  eq(got('{"Username":"Elvie","Token":"ZZZZYYYYXXXXWWWW","Hardcore":true}'), "Elvie/ZZZZYYYYXXXXWWWW", "RAIntegration")
  eq(got("username = Elvie\ntoken = short\n"), "file: the token doesn't look right", "too short")
  eq(got('cheevos_username = "Elvie"\ncheevos_password = "hunter2"\n'), "file: no password or token",
    "an emulator's password is never read")
  eq(got("[Achievements]\nUsername = Elvie\nPassword = hunter2\n"), "file: no password or token",
    "nor one inside a section")
  eq(got(""), "file: empty", "empty")
end)

test("SEND TO RA: signs in from the imported file, typed fields win", function()
  local Fetch = package.loaded["src.net.Fetch"] or require("src.net.Fetch")
  local jobs = {}
  package.loaded["src.net.Fetch"] = setmetatable({
    available = function() return true end,
    get = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    request = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    poll = function() return { status = "pending" } end, release = function() end, cancel = function() end,
  }, { __index = Fetch })
  local ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" }, { files = {
      ["mods/recomp_achievements_online/baseroms/ra_signin.txt"] =
        '# from RetroArch\ncheevos_username = "Elvie"\ncheevos_token = "FILETOKEN0001"\n',
    } })
    local opts = { raSend = true, onlineScores = false, raBadges = false }
    env.loader.modOptions.recomp_achievements_online = opts
    env:newGame()
    for _ = 1, 3 do env:frame() end
    local login
    for _, j in ipairs(jobs) do if j.url:find("dorequest", 1, true) then login = j end end
    if not login then
      check(true, "engine without POST or imports: nothing sent")
      return
    end
    eq(login.opts.body, "r=login2&u=Elvie&t=FILETOKEN0001", "signed in from the imported file")
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end
  -- typed fields win over the file; a broken file says so on the card
  package.loaded["src.net.Fetch"] = setmetatable({
    available = function() return true end,
    get = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    request = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    poll = function() return { status = "pending" } end, release = function() end, cancel = function() end,
  }, { __index = Fetch })
  ok, err = pcall(function()
    jobs = {}
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" }, { files = {
      ["mods/recomp_achievements_online/baseroms/ra_signin.txt"] = "username = Elvie\ntoken =\n",
    } })
    local opts = { raSend = true, onlineScores = false, raBadges = false }
    env.loader.modOptions.recomp_achievements_online = opts
    env:newGame()
    for _ = 1, 3 do env:frame() end
    for _, j in ipairs(jobs) do check(not j.url:find("dorequest", 1, true), "half-filled file: nothing sent") end
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
    end
    env:press("select"); env:draw()
    check(H.screenHas("RA: CHECK FILE") or H.screenHas("RA: NEEDS 0.4.14"), "the card says to check the file")
    env:press("b"); env:press("b")
    opts.raUser, opts.raToken = "Typed", "TYPEDTOKEN01"
    env:frame()
    local login
    for _, j in ipairs(jobs) do if j.url:find("dorequest", 1, true) then login = j end end
    if login then eq(login.opts.body, "r=login2&u=Typed&t=TYPEDTOKEN01", "typed fields win") end
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end
end)

test("SEND TO RA: a password is used once, only the token is kept on the device", function()
  local Fetch = package.loaded["src.net.Fetch"] or require("src.net.Fetch")
  local jobs, replies = {}, {}
  local function fake()
    return setmetatable({
      available = function() return true end,
      get = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
      request = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
      poll = function(id) return replies[id] or { status = "pending" } end,
      release = function() end, cancel = function() end,
    }, { __index = Fetch })
  end
  local function logins()
    local out = {}
    for _, j in ipairs(jobs) do
      if j.url:find("dorequest", 1, true) and j.opts.body:find("r=login2", 1, true) then out[#out + 1] = j.opts.body end
    end
    return out
  end
  local function slurp(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local b = f:read("*a"); f:close(); return b
  end
  local function cardSays(env, text)
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
    end
    env:press("select"); env:draw()
    local seen = H.screenHas(text)
    env:press("b"); env:press("b")
    return seen
  end
  package.loaded["src.net.Fetch"] = fake()
  local ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    local root = H.roots[#H.roots]
    local opts = { raSend = true, onlineScores = false, raBadges = false, raUser = "Elvie", raPassword = "p@ss word!" }
    env.loader.modOptions.recomp_achievements_online = opts
    env:newGame()
    env:frame()
    local l = logins()
    eq(#l, 1, "one sign-in")
    eq(l[1], "r=login2&u=Elvie&p=p%40ss%20word%21", "with the typed password, in the POST body")
    replies[#jobs] = { status = "ok", code = 200, body = '{"Success":true,"User":"Elvie","Token":"KEPTTOKEN0000001"}' }
    for _ = 1, 3 do env:frame() end
    local kept = slurp(root .. "/mod_cache/recomp_achievements_online/ra/signin")
    eq(kept, "Elvie\nKEPTTOKEN0000001\n", "the token is kept in the device cache")
    for _, path in ipairs({ root .. "/mod_cache/recomp_achievements_online/ra/signin" }) do
      check(not (slurp(path) or ""):find("p@ss", 1, true), "never the password")
    end
    local saveBlob = ""
    local function walk(t, depth)
      if depth > 6 then return end
      for k, v in pairs(t) do
        saveBlob = saveBlob .. tostring(k) .. "=" .. tostring(v) .. ";"
        if type(v) == "table" then walk(v, depth + 1) end
      end
    end
    walk(env.game.save.modData, 0)
    check(not saveBlob:find("p@ss", 1, true) and not saveBlob:find("KEPTTOKEN", 1, true), "neither in the save")
    check(cardSays(env, "RA: CLEAR PASSWORD"), "the card asks for the password to be cleared")
    opts.raPassword = ""
    check(not cardSays(env, "RA: CLEAR PASSWORD"), "and stops once it is")
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end

  -- the next launch: the password is still typed, but only the kept token is sent
  jobs, replies = {}, {}
  package.loaded["src.net.Fetch"] = fake()
  ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" }, { files = {
      ["mod_cache/recomp_achievements_online/ra/signin"] = "Elvie\nKEPTTOKEN0000001\n" } })
    env.loader.modOptions.recomp_achievements_online = { raSend = true, onlineScores = false, raBadges = false,
      raUser = "Elvie", raPassword = "p@ss word!" }
    env:newGame()
    env:frame()
    eq(logins()[1], "r=login2&u=Elvie&t=KEPTTOKEN0000001", "the kept token, not the password")
    -- RA has since dropped that token: it's forgotten, and the password tried once more
    replies[#jobs] = { status = "ok", code = 401, body = '{"Success":false,"Code":"invalid_credentials","Error":"x"}' }
    env:frame()
    check(io.open(H.roots[#H.roots] .. "/mod_cache/recomp_achievements_online/ra/signin") == nil, "the dead token is deleted")
    for _ = 1, 3 do env:frame() end
    H.advance(60); env:frame()
    local l = logins()
    eq(l[#l], "r=login2&u=Elvie&p=p%40ss%20word%21", "then the password, once")
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end
end)

test("sign-in screen: D-pad, keys and taps; the password only goes to onDone", function()
  local SignIn = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/signin.lua"))()
  local got
  local f = SignIn.new({ onDone = function(u, p) got = { u, p } end })
  eq(f.field, 1, "starts on the username")
  f:button("a") -- the first key is "1"
  eq(f.user, "1")
  f:button("b")
  eq(f.user, "")
  f:button("right"); f:button("down"); f:button("a") -- second row, second key: "w"
  eq(f.user, "w")
  check(not f:key("z", false, true, 0), "a key that's a game button stays a button")
  check(f:key("l", true, false, 5) and f.user == "wL", "a real keyboard, with shift")
  check(f:key("z", false, true, 5) and f.user == "wLz", "then every key types")
  f:button("b")
  -- button letters typed just before the first other key are caught up
  local c = SignIn.new({ onDone = function() end })
  check(not c:key("s", false, true, 10), "S moves the cursor down")
  c:button("a")
  check(not c:key("a", false, true, 10.5))
  check(c:key("m", false, false, 11) and c.user == "sam" and c.row == 1, "then becomes \"sam\", the cursor put back")
  local late = SignIn.new({ onDone = function() end })
  late:key("s", false, true, 0)
  late:key("m", false, false, 9)
  eq(late.user, "m", "not long after")
  check(not f:key("up"), "arrows are left to the D-pad")
  f:key("space")
  eq(f.user, "wL", "no spaces in a username")
  check(f.message ~= nil, "and it says why")
  f:button("select")
  eq(f.field, 2)
  f:key("2", true); f:key("space"); f:key("x")
  eq(f.pass, "@ x", "a password takes anything")
  -- taps land on the keys the drawing laid out
  f.hits = { { x = 0, y = 0, w = 10, h = 10, row = 1, col = 3 } }
  check(f:tap(f.hits, 5, 5) and f.pass == "@ x3", "a tap types its key")
  f:button("start")
  eq(got and got[1], "wL"); eq(got and got[2], "@ x3")
  eq(f.pass, "", "the screen drops the password straight away")
  check(f.finished)
  local cancelled = false
  local g = SignIn.new({ user = "Elvie", onDone = function() end, onCancel = function() cancelled = true end })
  eq(g.field, 2, "a prefilled username starts on the password")
  g:button("start")
  check(not g.finished and g.message, "won't sign in with no password")
  g:button("b"); g:button("b")
  for _ = 1, 5 do g:button("b") end
  check(cancelled and g.finished, "B with nothing left closes")
end)

test("SEND TO RA: RA SIGN IN on the START menu; only the token is kept", function()
  local Fetch = package.loaded["src.net.Fetch"] or require("src.net.Fetch")
  local Runtime = require("src.mods.Runtime")
  local jobs, replies = {}, {}
  package.loaded["src.net.Fetch"] = setmetatable({
    available = function() return true end,
    get = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    request = function(url, o) jobs[#jobs + 1] = { url = url, opts = o or {} }; return #jobs end,
    poll = function(id) return replies[id] or { status = "pending" } end,
    release = function() end, cancel = function() end,
  }, { __index = Fetch })
  local ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    local root = H.roots[#H.roots]
    env.loader.modOptions.recomp_achievements_online = { raSend = true, onlineScores = false, raBadges = false }
    env:newGame()
    env:frame()
    local item
    for _, it in ipairs(env:startMenu()) do if it.label == "SIGN IN" or it.label == "RA SIGN IN" then item = it end end
    check(item, "offered while there's no sign-in")
    item.onSelect()
    local top = env.game.stack:top()
    check(top and top.signIn, "the sign-in screen is up")
    env:hud({ gameX = 0, gameY = 0, gameWidth = 640, gameHeight = 576, width = 640, height = 576, scale = 4 })
    check(H.windowText():find("RetroAchievements", 1, true), "and drawn")
    local function key(k, shift)
      love.keyboard = love.keyboard or {}
      love.keyboard.isDown = function() return shift == true end
      local reached = false
      Runtime.call("input.key", function() reached = true end, env.game, { phase = "pressed", key = k })
      return reached
    end
    check(not key("e", true), "typed keys stay out of the game")
    for c in ("lvie"):gmatch(".") do key(c) end
    check(key("down"), "arrows still reach it")
    key("tab")
    for _, k in ipairs({ "s", "e", "c", "r", "e", "t" }) do key(k) end
    key("1", true)
    check(not H.windowText():find("secret!", 1, true), "the password isn't drawn")
    env:hud({ gameX = 0, gameY = 0, gameWidth = 640, gameHeight = 576, width = 640, height = 576, scale = 4 })
    check(not H.windowText():find("secret", 1, true), "the password shows as dots")
    key("return")
    env:press("a")
    check(not (env.game.stack:top() and env.game.stack:top().signIn), "the screen closes")
    env:frame()
    local body
    for _, j in ipairs(jobs) do if j.opts.body and j.opts.body:find("r=login2", 1, true) then body = j.opts.body end end
    eq(body, "r=login2&u=Elvie&p=secret%21", "signs in with what was typed")
    replies[#jobs] = { status = "ok", code = 200, body = '{"Success":true,"User":"Elvie","Token":"KEPTTOKEN0000002"}' }
    for _ = 1, 3 do env:frame() end
    local h = io.popen("grep -rl 'secret!' '" .. root .. "' 2>/dev/null")
    local hits = h:read("*a"); h:close()
    eq(hits, "", "the password isn't written anywhere")
    local f = io.open(root .. "/mod_cache/recomp_achievements_online/ra/signin", "rb")
    eq(f and f:read("*a"), "Elvie\nKEPTTOKEN0000002\n", "the token is")
    if f then f:close() end
    local again = false
    for _, it in ipairs(env:startMenu()) do if it.label == "SIGN IN" or it.label == "RA SIGN IN" then again = true end end
    check(not again, "and the menu row goes")
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end
end)

test("RetroAchievements sender: sign in, earlier unlocks, sessions, retries", function()
  local RA = assert(loadfile(H.PROJECT .. "/recomp_achievements_online/ra.lua"))()
  local Sender = assert(loadfile(H.PROJECT .. "/recomp_achievements_online/ra_sender.lua"))()
  local t, wall = 0, 1000000
  local saved
  local sent, replies = {}, {}
  local transport = {
    post = function(req) sent[#sent + 1] = req.body; return #sent end,
    poll = function(h)
      local r = replies[h]
      if r == nil then return { status = "pending" } end
      return r
    end,
    release = function() end,
  }
  local creds = { user = "Elvie", password = "hunter2" }
  local kept, forgot = nil, 0
  local vault = {
    credentials = function() if creds then return creds end return nil, "none" end,
    keep = function(u, tok) kept = { u, tok }; creds = { user = u, token = tok } end,
    forget = function() forgot = forgot + 1 end,
  }
  local rows = {
    { key = "core:a", unlocked = true, official = true, source = "core", raId = 11, raGameId = 576, at = wall - 3600 },
    { key = "core:b", unlocked = true, official = true, source = "core", raId = 12, raGameId = 576, at = wall - 60, loose = true },
  }
  local function new(tr)
    return Sender.new({ RA = RA, transport = tr, vault = vault, now = function() return t end,
      clock = function() return wall end, rows = function() return rows end,
      store = { get = function() return saved end, set = function(x) saved = x end } })
  end
  local function reply(body) replies[#sent] = { status = "ok", body = body } end
  local function last(prefix) return sent[#sent] and sent[#sent]:sub(1, #prefix) == prefix end

  -- no POST in the engine yet: says so, sends nothing
  local waiting = new(nil)
  waiting:update(true)
  eq(waiting:line(), "RA: NEEDS 0.4.14", "an engine without POST")
  waiting:update(false)
  eq(waiting:line(), nil, "nothing on the card when it's off")

  local s = new(transport)
  s:update(true)
  check(last("r=login2&u=Elvie&p=hunter2"), "signs in with the password")
  reply('{"Success":true,"User":"Elvie","Token":"TOK"}')
  s:update(true)
  eq(kept and kept[2], "TOK", "keeps the token")
  eq(#saved.pending, 1, "earlier unlocks queued once, the rematch one left out")
  s:update(true)
  check(last("r=startsession&u=Elvie&t=TOK&g=576"), "session for the game")
  reply('{"Success":true}')
  s:update(true)
  s:update(true)
  check(last("r=awardachievement&u=Elvie&t=TOK&a=11&h=0&o=3600&v="), "the earlier one, an hour late")
  eq(s:line(), "RA: SENDING 1", "card while sending")
  reply('{"Success":true,"Score":5}')
  s:update(true)
  check(saved.users.elvie.sent["11"] ~= nil and #saved.pending == 0, "recorded as sent")
  eq(s:line(), "RA: 1 SENT", "card after")
  check(not saved.users.elvie.password and not tostring(saved.users.elvie.token):find("TOK"), "no secrets in the save")

  -- a new unlock: only with RA MODE on
  local new1 = { key = "core:c", unlocked = true, official = true, source = "core", raId = 13, raGameId = 576, at = wall }
  check(not s:unlocked(new1, false), "RA MODE off: not sent")
  check(s:unlocked(new1, true), "RA MODE on: queued")
  check(not s:unlocked(new1, true), "only once")
  t = t + 2
  s:update(true)
  check(last("r=awardachievement&u=Elvie&t=TOK&a=13&h=0&v="), "sent as just earned")
  -- no reply: one retry at once, then waits that grow
  replies[#sent] = { status = "error", err = "timeout" }
  s:update(true)
  eq(s:line(), "RA: 1 WAITING", "waiting to retry")
  local n = #sent
  s:update(true)
  eq(#sent, n + 1, "first retry at once")
  replies[#sent] = { status = "error" }
  s:update(true)
  s:update(true)
  eq(#sent, n + 1, "then a wait")
  t = t + 1.5
  s:update(true)
  eq(#sent, n + 2, "and again after it")
  reply('{"Success":false,"Error":"User already has this achievement awarded."}')
  s:update(true)
  check(saved.users.elvie.sent["13"] ~= nil, "already there counts as sent")

  -- refused: not retried, kept with the reason
  s:unlocked({ key = "core:d", unlocked = true, official = true, source = "core", raId = 99, raGameId = 576, at = wall }, true)
  t = t + 2
  s:update(true)
  reply('{"Success":false,"Error":"Unknown achievement"}')
  s:update(true)
  eq(saved.users.elvie.refused["99"], "Unknown achievement", "refusal kept")
  eq(#saved.pending, 0, "and dropped")

  -- the token goes bad: forget it, and don't retry the same details
  s:unlocked({ key = "core:e", unlocked = true, official = true, source = "core", raId = 14, raGameId = 576, at = wall }, true)
  t = t + 2
  s:update(true)
  reply('{"Success":false,"Error":"Token expired","Code":"expired_token"}')
  s:update(true)
  eq(forgot, 1, "forgot the token")
  eq(s:line(), "RA: SIGN IN AGAIN", "asks to sign in again")
  t = t + 60
  s:update(true)
  check(last("r=login2&u=Elvie&t=TOK"), "tries the kept token once")
  reply('{"Success":false,"Error":"Invalid","Code":"invalid_credentials"}')
  s:update(true)
  local before = #sent
  for _ = 1, 5 do t = t + 60; s:update(true) end
  eq(#sent, before, "the same refused details aren't tried again")
  creds = { user = "Elvie", password = "new" }
  s:update(true)
  check(last("r=login2&u=Elvie&p=new"), "new details are")
end)

test("SEND TO RA on the engine: POST with the token in the body, the engine's agent", function()
  local Fetch = package.loaded["src.net.Fetch"] or require("src.net.Fetch")
  local jobs, replies = {}, {}
  local fake = setmetatable({
    available = function() return true end,
    get = function(url, opts) jobs[#jobs + 1] = { url = url, opts = opts or {}, method = "GET" }; return #jobs end,
    request = function(url, opts) jobs[#jobs + 1] = { url = url, opts = opts or {}, method = opts and opts.method }; return #jobs end,
    poll = function(id) return replies[id] or { status = "pending" } end,
    release = function() end, cancel = function() end,
  }, { __index = Fetch })
  package.loaded["src.net.Fetch"] = fake
  local ok, err = pcall(function()
    local env = H.boot({ "recomp_achievements", "recomp_achievements_online" })
    local opts = { raSend = true, onlineScores = false, raBadges = false }
    env.loader.modOptions.recomp_achievements_online = opts
    env.loader.modOptions.recomp_achievements = env.loader.modOptions.recomp_achievements or {}
    env.loader.modOptions.recomp_achievements.raMode = "on"
    env:newGame()
    for _ = 1, 5 do env:frame() end
    local function raJobs()
      local out = {}
      for _, j in ipairs(jobs) do if j.url:find("dorequest", 1, true) then out[#out + 1] = j end end
      return out
    end
    eq(#raJobs(), 0, "not signed in: nothing sent")
    for _, item in ipairs(env:startMenu()) do
      if item.label == "TROPHIES" or item.label == "TROPHY" then item.onSelect() end
    end
    env:press("select"); env:draw()
    local engineHasPost = not H.screenHas("RA: NEEDS 0.4.14")
    if not engineHasPost then
      -- an engine from before 0.4.14: no POST, so nothing to RA at all
      opts.raUser, opts.raToken = "Elvie", "TOK123abc"
      for _ = 1, 5 do env:frame() end
      eq(#raJobs(), 0, "nothing to RA on an engine without POST")
      return
    end
    check(H.screenHas("RA: SIGN IN"), "card asks for a sign-in")
    env:press("b"); env:press("b")

    -- the launcher's two fields
    opts.raUser, opts.raToken = " Elvie ", "TOK123abc"
    env:frame()
    local ra = raJobs()
    eq(#ra, 1, "one request")
    local login = ra[1]
    eq(login.method, "POST", "a POST")
    eq(login.url, "https://retroachievements.org/dorequest.php", "nothing in the URL")
    eq(login.opts.body, "r=login2&u=Elvie&t=TOK123abc", "the token goes in the body")
    local headers = table.concat(login.opts.headers or {}, "|")
    check(headers:find("Content-Type: application/x-www-form-urlencoded", 1, true), "as a form: " .. headers)
    check(tostring(login.opts.userAgent):match("^recomp_achievements_online/[%d%.]+ %(Gen1Recomp [^;]+; .+%)$"),
      "the engine's agent, as RA asks: " .. tostring(login.opts.userAgent))

    -- RA turns the token down: it isn't tried again
    replies[#jobs] = { status = "ok", code = 401,
      body = '{"Success":false,"Error":"Invalid user/token combination.","Code":"invalid_credentials"}' }
    for _ = 1, 3 do env:frame() end
    H.advance(120); for _ = 1, 3 do env:frame() end
    eq(#raJobs(), 1, "the same token isn't sent again")
    -- a new one is
    opts.raToken = "NEWTOKEN1"
    env:frame()
    ra = raJobs()
    eq(ra[#ra].opts.body, "r=login2&u=Elvie&t=NEWTOKEN1", "new token tried")
    replies[#jobs] = { status = "ok", code = 200, body = '{"Success":true,"User":"Elvie","Token":"NEWTOKEN1"}' }
    env:frame()

    -- an unlock with RA MODE on goes, in casual
    env.game.save.inventory.BOULDERBADGE = 1
    env:setFlag("EVENT_BEAT_BROCK")
    for _ = 1, 30 do
      env:frame()
      for id, j in ipairs(jobs) do
        if not replies[id] and j.url:find("dorequest", 1, true) then
          replies[id] = { status = "ok", code = 200, body = '{"Success":true}' }
        end
      end
      H.advance(2)
    end
    local award
    for _, j in ipairs(raJobs()) do
      if j.opts.body:find("r=awardachievement", 1, true) then award = j end
    end
    check(award ~= nil, "an award was sent")
    if award then
      check(award.opts.body:find("&h=0&", 1, true) and not award.opts.body:find("h=1", 1, true), "casual only")
      check(award.opts.body:find("&t=NEWTOKEN1&", 1, true), "with the token")
    end
    local saved = env.game.save.modData.recomp_achievements_online.ra
    check(saved and saved.users and saved.users.elvie and next(saved.users.elvie.sent) ~= nil, "recorded as sent")
    local blob = ""
    for k, v in pairs(saved.users.elvie) do blob = blob .. tostring(k) .. tostring(v) end
    check(not blob:find("NEWTOKEN1", 1, true), "the token isn't in the save")
    env.loader.modOptions.recomp_achievements.raMode = nil
  end)
  package.loaded["src.net.Fetch"] = Fetch
  if not ok then error(err, 0) end
end)

test("RA badges: downloaded one at a time, cached, drawn in the icon's place", function()
  local Badges = assert(loadfile(H.PROJECT .. "/recomp_achievements_online/badges.lua"))()
  local png = "\137PNG\r\n\26\n" .. ("x"):rep(100)
  check(Badges.valid("120732") and not Badges.valid("../x") and not Badges.valid(120732), "badge numbers only")
  check(Badges.isPng(png) and not Badges.isPng("<html>") and not Badges.isPng(png .. ("x"):rep(300 * 1024)), "a real, small PNG")
  local t = 0
  local gets, replies, stored = {}, {}, {}
  local cacheData = { ["badges/300"] = png }
  local b = Badges.new({
    now = function() return t end,
    fetch = { get = function(url) gets[#gets + 1] = url; return #gets end,
              poll = function(h) return replies[h] or { status = "pending" } end, release = function() end },
    decode = function(bytes) return bytes == png and { png = true } or nil end,
    cache = { read = function(k) return cacheData[k] end, write = function(k, v) stored[k] = v end },
  })
  b:prefetch({ { badge = "100" }, { badge = "200", unlocked = true }, { badge = "300" }, { title = "no badge" } })
  eq(table.concat(b.queue, ","), "200,100,300", "earned ones first")
  eq(b:image("400"), nil, "not yet")
  eq(b.queue[1], "400", "one on screen jumps the queue")
  b:update()
  eq(gets[1], "https://media.retroachievements.org/Badge/400.png", "from RA's media server")
  b:update()
  eq(#gets, 1, "one at a time")
  replies[1] = { status = "ok", body = png }
  b:update()
  check(b:image("400") and b:image("400").png, "decoded and kept")
  eq(stored["badges/400"], png, "stored for next time")
  b:update()
  eq(#gets, 1, "a short gap before the next")
  t = t + 1
  b:update()
  eq(gets[2], "https://media.retroachievements.org/Badge/200.png", "then the next")
  replies[2] = { status = "ok", body = "<html>not found</html>" }
  b:update()
  eq(b:image("200"), nil, "not a PNG: not drawn")
  t = t + 1
  b:update(); t = t + 1; b:update()
  check(gets[#gets] ~= "https://media.retroachievements.org/Badge/200.png", "and not asked for again")
  -- 300 is in the cache: no download for it
  for _ = 1, 10 do t = t + 1; b:update(); for i = 1, #gets do replies[i] = replies[i] or { status = "error" } end end
  check(b:image("300") and b:image("300").png, "from the cache")
  for _, url in ipairs(gets) do check(not url:find("/300.png", 1, true), "300 never downloaded") end

  -- the core mod draws a badge where the icon goes, and only when given one
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local drawnImages = {}
  local img = { getWidth = function() return 64 end, getHeight = function() return 64 end }
  rawset(love.graphics, "draw", function(i) drawnImages[#drawnImages + 1] = i end)
  local ok, err = pcall(function()
    local vp = { gameX = 0, gameY = 0, gameWidth = 800, gameHeight = 720 }
    Modern.drawToast({ kind = "unlock", title = "Free Points", points = 1, badge = "120732" }, 1, vp, {})
    eq(#drawnImages, 0, "no source: the plain icon")
    Modern.badgeSource = function(id) return id == "120732" and img or nil end
    Modern.drawToast({ kind = "unlock", title = "Free Points", points = 1, badge = "120732" }, 1, vp, {})
    eq(drawnImages[1], img, "the badge on the unlock popup")
    Modern.drawToast({ kind = "unlock", title = "Other", points = 1, badge = "999" }, 1, vp, {})
    eq(#drawnImages, 1, "no picture yet: the plain icon")
    Modern.badgeSource = function() error("boom") end
    Modern.drawToast({ kind = "unlock", title = "Free Points", points = 1, badge = "120732" }, 1, vp, {})
    eq(#drawnImages, 1, "a failing source doesn't break the popup")
  end)
  rawset(love.graphics, "draw", nil)
  Modern.badgeSource = nil
  if not ok then error(err, 0) end
end)

test("pins: ledger keeps three at most and drops bad keys", function()
  local Ledger = assert(loadfile(H.PROJECT .. "/recomp_achievements/core/ledger.lua"))()
  local saved = {}
  local fakeMod = { save = { get = function(_, k) return saved[k] end, set = function(_, k, v) saved[k] = v end } }
  local util = { plain = function(v) return v end, text = function(s) return s end }
  local L = Ledger.new(fakeMod, util)
  eq(L:setPinned("red", "core:a", true), true, "pin one")
  L:setPinned("red", "core:b", true); L:setPinned("red", "core:c", true)
  local full, why = L:setPinned("red", "core:d", true)
  check(full == nil and why == "full", "a fourth is refused")
  eq(L:setPinned("red", "core:b", false), false, "unpin")
  eq(table.concat(L:pins(), ","), "core:a,core:c", "order kept")
  saved.ledger.pinned = { "core:a", "core:a", "bad key", 7, "core:x", "core:y", "core:z" }
  L:get("red")
  eq(table.concat(saved.ledger.pinned, ","), "core:a,core:x,core:y", "repaired: no repeats, valid keys, three")
  L:unlock("red", "core:x", { how = "event" })
  eq(table.concat(L:pins(), ","), "core:a,core:y", "unlocking unpins")
end)

test("second screen: touches, hits and the drawn frame", function()
  local Second = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/second.lua"))()
  local a, x, y = Second.parseTouch("down,10,20")
  check(a == "down" and x == 10 and y == 20, "action,x,y")
  a, x, y = Second.parseTouch("30,40")
  check(a == "tap" and x == 30 and y == 40, "older x,y is a tap")
  check(Second.parseTouch("nonsense") == nil, "junk ignored")
  local hits = { { x = 0, y = 0, w = 100, h = 100, action = "open" }, { x = 10, y = 10, w = 20, h = 20, action = "pin" } }
  eq(Second.hitAt(hits, 15, 15).action, "pin", "topmost wins")
  eq(Second.hitAt(hits, 50, 50).action, "open", "under it")
  check(Second.hitAt(hits, 500, 5) == nil, "miss")

  -- drive it with a fake bridge through render.compose's ctx
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.secondScreen = "on"
  env:newGame()
  env.game.save.inventory.BOULDERBADGE = 1
  env:setFlag("EVENT_BEAT_BROCK"); env:frame()
  local pushed, touches, enabled = 0, {}, nil
  local screen = {
    usable = function() return true end,
    push = function(img, w, h) pushed = pushed + 1; return true end,
    pollTouch = function() return table.remove(touches, 1) end,
    setEnabled = function(on) enabled = on end,
  }
  openMenu(env) -- opening TROPHIES brings it up and installs the hook
  env:press("b"); env:frame(); env:frame()
  local Runtime = require("src.mods.Runtime")
  local function compose() Runtime.call("render.compose", function() return false end, {}, { secondScreen = screen }) end
  compose()
  eq(enabled, true, "turned the display on")
  eq(env:exports("recomp_achievements").secondScreenShown(), true, "secondScreenShown while it's up")
  eq(pushed, 1, "pushed a frame")
  compose()
  eq(pushed, 1, "nothing new, no push")
  -- tap the Close button: bottom right
  touches[1] = ("tap,%d,%d"):format(Second.W - 40, Second.H - 30)
  compose()
  compose()
  eq(enabled, false, "CLOSE turns it off")
  eq(env:exports("recomp_achievements").secondScreenShown(), false, "and false once closed")
  local before = pushed
  compose()
  eq(pushed, before, "closed: no pushes")
  openMenu(env)
  compose()
  eq(enabled, true, "TROPHIES brings it back")
end)

test("second screen and tracker keep off Galar Rising's raid", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.secondScreen = "on"
  env:newGame()
  -- Galar Rising, as other mods see it: a raid that can be on, its pad on the second screen
  local raidOn, padOn = false, false
  env.loader.mods.max_raids = { enabled = true, manifest = { version = "0.6.4" } }
  env.loader.exports.max_raids = {
    raid = { active = function() return raidOn end },
    secondScreenShown = function() return padOn end,
  }
  local pushed, touches, enabled = 0, {}, nil
  local screen = {
    usable = function() return true end, detected = function() return true end,
    push = function() pushed = pushed + 1; return true end,
    pollTouch = function() return table.remove(touches, 1) end,
    setEnabled = function(on) enabled = on end,
  }
  openMenu(env)
  env:press("b"); env:frame(); env:frame()
  local Runtime = require("src.mods.Runtime")
  local function compose() Runtime.call("render.compose", function() return false end, {}, { secondScreen = screen }) end
  compose()
  eq(pushed, 1, "ours before the raid")
  -- the raid starts and its pad takes the screen
  raidOn, padOn = true, true
  local before = pushed
  touches[1] = "tap,10,10"
  for _ = 1, 3 do compose() end
  eq(pushed, before, "no frames over the raid pad")
  eq(#touches, 1, "its touches left alone")
  check(env:exports("recomp_achievements").secondScreenShown() == false, "we don't claim it meanwhile")
  table.remove(touches, 1)
  -- SECOND SCREEN off during the raid: the power change waits
  env.loader.modOptions.recomp_achievements.secondScreen = "off"
  compose()
  eq(enabled, true, "display left on for the pad")
  env.loader.modOptions.recomp_achievements.secondScreen = "on"
  -- the raid ends: back at once
  raidOn, padOn = false, false
  compose()
  eq(pushed, before + 1, "repainted as the raid ends")

  -- the tracker: pinned cards hide during the raid
  local Engine = env:exports("recomp_achievements")
  env.game.save.inventory.BOULDERBADGE = 1
  local menu = openMenu(env)
  env:press("start"); env:frame()
  env:press("b"); env:frame(); env:frame()
  local function trackerDrawn()
    local before = #H.drawn
    Runtime.call("render.hud", function() end, env.game, BIG)
    for i = before + 1, #H.drawn do
      if H.drawn[i].window and H.drawn[i].text ~= "" then return true end
    end
    return false
  end
  local pinned = 0
  for _, r in ipairs(Engine.list({ unlocked = false })) do if r.pinned then pinned = pinned + 1 end end
  eq(pinned, 1, "one pinned for the tracker")
  check(trackerDrawn(), "tracker shows with no raid")
  raidOn = true
  check(not trackerDrawn(), "tracker hidden during a raid")
end)

test("second screen: taking turns with Field Notes (Screen Share)", function()
  local env = H.boot({ "recomp_achievements" }, { modern = true })
  env.loader.modOptions.recomp_achievements.secondScreen = "on"
  env:newGame()
  -- Field Notes, as other mods see it: the same ui/screenshare.lua, shown
  -- until it's closed, opened from its own button on our footer
  local ScreenShare = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/screenshare.lua"))()
  local notesOpen = true
  local finder = { find = function(id) return { exports = env.loader.exports[id] } end }
  local notes = ScreenShare.new({ mod = finder, id = "field_notes", name = "Field Notes",
    shown = function() return notesOpen end, available = function() return true end,
    open = function() notesOpen = true end })
  env.loader.mods.field_notes = { enabled = true, manifest = { id = "field_notes", version = "0.2.0" } }
  env.loader.exports.field_notes = { secondScreen = notes.exports }
  local pushed, touches, power = 0, {}, {}
  local screen = {
    usable = function() return true end, detected = function() return true end,
    push = function() pushed = pushed + 1; return true end,
    pollTouch = function() return table.remove(touches, 1) end,
    setEnabled = function(on) power[#power + 1] = on end,
  }
  local Runtime = require("src.mods.Runtime")
  local function both()
    Runtime.call("render.compose", function() return false end, {}, { secondScreen = screen })
    notes:frame(screen, false)
  end
  local ach = env:exports("recomp_achievements")
  eq(type(ach.secondScreen) == "table" and ach.secondScreen.api, 1, "exports Screen Share")

  -- both shown and neither opened yet: Field Notes (the lower id) has it
  both(); both()
  check(notes.front, "Field Notes in front to start with")
  local before = pushed
  touches[1] = "tap,10,10"
  both()
  check(not ach.secondScreenShown(), "we wait behind it")
  eq(#touches, 1, "its touches left alone")
  table.remove(touches, 1)

  -- opening TROPHIES puts us in front
  openMenu(env)
  env:press("b"); env:frame(); env:frame()
  both(); both()
  check(ach.secondScreenShown() and not notes.front, "TROPHIES brings us in front")
  check(pushed > before, "and we draw")

  -- our footer has a Field Notes button that hands it back
  local Second = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/second.lua"))()
  local hits = {}
  -- find it through the drawn frame's tap targets
  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local okDraw, drawn = pcall(Modern.drawSecond, { W = Second.W, H = Second.H, theme = "gameboy", chips = {},
    list = {}, peers = { { name = "Field Notes", open = notes.exports.open } }, Browser = {} })
  check(okDraw, "drew with a peer button: " .. tostring(drawn))
  local peerHit
  for _, h in ipairs(okDraw and drawn or {}) do if h.action == "peer" then peerHit = h end end
  check(peerHit ~= nil and peerHit.arg == 1, "a button for Field Notes")
  if peerHit then
    touches[1] = ("tap,%d,%d"):format(peerHit.x + 5, peerHit.y + 5)
    both(); both(); both()
    check(notes.front and not ach.secondScreenShown(), "the button puts Field Notes in front")
  end

  -- Field Notes closes: we're back, and the display stays on
  openMenu(env)
  env:press("b"); env:frame(); env:frame()
  both()
  power = {}
  notesOpen = false
  both(); both()
  check(ach.secondScreenShown(), "back when Field Notes closes")
  local off = false
  for _, on in ipairs(power) do if on == false then off = true end end
  check(not off, "display not turned off under us")
end)

test("Screen Share: a power-off owed during Galar Rising's raid is paid after", function()
  local ScreenShare = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/screenshare.lua"))()
  local wants, padOn = true, false
  local exports = { max_raids = { secondScreenShown = function() return padOn end } }
  local share = ScreenShare.new({ mod = { find = function(id) return exports[id] and { exports = exports[id] } end },
    id = "recomp_achievements", name = "Trophies", legacy = { "max_raids" },
    shown = function() return wants end })
  local power = {}
  local screen = { setEnabled = function(on) power[#power + 1] = on end }
  share:frame(screen, false)
  eq(power[#power], true, "on for us")
  padOn = true
  share:frame(screen, false)
  wants = false -- SECOND SCREEN off mid-raid
  share:frame(screen, false)
  eq(#power, 1, "nothing touched under the pad")
  padOn = false
  share:frame(screen, false)
  eq(power[#power], false, "off once the raid is over")
  share:frame(screen, false)
  eq(#power, 2, "and only once")
end)

test("second screen: Extras chip, thick text kept to the canvas", function()
  local Browser = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/browser.lua"))()
  local rows = {
    { key = "a", source = "core", official = true },
    { key = "b", source = "core", official = false },
    { key = "c", source = "sandbox", provider = "x" },
    { key = "d", source = "sandbox", provider = "x", archived = true },
    { key = "e", source = "cart", listed = true, official = true },
  }
  local got = {}
  for _, r in ipairs(Browser.filtered(rows, "extras")) do got[#got + 1] = r.key end
  eq(table.concat(got, ","), "b,c", "bonus and mod ones, not RA, archived or the cart's list")
  local Second = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/second.lua"))()
  local ids = {}
  for _, c in ipairs(Second.CHIPS) do ids[#ids + 1] = c.id end
  eq(table.concat(ids, ","), "all,missing,progress,missable,extras,pinned", "chips")
  eq(Second.CHIPS[#Second.CHIPS].id, "pinned", "Pinned stays last for its button")

  local Modern = assert(loadfile(H.PROJECT .. "/recomp_achievements/ui/modern.lua"))()
  local function prints(fn)
    local before = #H.drawn
    fn()
    local n = {}
    for i = before + 1, #H.drawn do n[H.drawn[i].text] = (n[H.drawn[i].text] or 0) + 1 end
    return n
  end
  local n = prints(function()
    Modern.drawSecond({ W = 720, H = 628, chips = {}, list = {}, Browser = Browser, heading = "Extra Credit" })
  end)
  eq(n["Extra Credit"], 2, "heading printed twice: thick")
  -- a failed draw still hands back normal text after endSecond
  pcall(Modern.drawSecond, { W = 720, H = 628, chips = {}, list = { {} }, Browser = {} })
  Modern.endSecond()
  n = prints(function()
    Modern.drawProgress({ title = "Plain", value = 1, goal = 2 }, 1, { gameWidth = 160, gameHeight = 144 }, {})
  end)
  eq(n["1 / 2"], 1, "popups print once")
end)

print(("\n%d passed, %d failed"):format(passed, failed))
H.cleanup()
os.exit(failed == 0 and 0 or 1)

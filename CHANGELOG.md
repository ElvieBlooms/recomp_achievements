# Changelog

## 3.0.1

### Changed
- Yellow's partner checks (the mood and reaction achievements, Pikachu
  League, and the Jessie & James battles with only Pikachu) follow the
  partner a mod names through gen1recomp's partner.species hook (0.4.18),
  so they count Clefairy on the Pokémon Pink cart. Plain Yellow is
  unchanged.

## 3.0.0

RetroAchievements, properly: their wording, their badges, and your unlocks
on your own account.

### New
- **HeartGold, SoulSilver, Black and White** (Gen1Recomp 0.4.35 or later),
  with RetroAchievements' lists for all four: 551 entries, 387 of them with
  a check. Badges, the League, legendaries, the Pokédex, gifts, trades, TMs,
  every trainer and item in an area, HeartGold's and SoulSilver's gym
  challenges, the Fighting Dojo and the Frontier prints, and Black's and
  White's story fights. What isn't checked yet is listed in docs/COVERAGE.md.
  The leaderboard and the Discord bot have the four games too. They're a
  work in progress: SEND TO RA doesn't send their unlocks yet.
- **RA MODE** in the options. On, achievements count only the way
  RetroAchievements' wording allows: no rematches from other mods for the
  Gen 1 leader challenges and Blue's one-visit gym sweeps, or for the Gen 3
  gym trainer sweeps after the leader. Off is unchanged, except that an
  unlock earned through a rematch is now marked as one in the save.
- **SEND TO RA** in Recomp Achievements Online: casual unlocks to
  RetroAchievements with your own account. Sign in with **RA SIGN IN** on
  the START menu (username and password on an on-screen keyboard), by
  importing the ra_signin.txt template or an emulator's config
  (RetroArch, DuckStation, PCSX2, Dolphin, RAIntegration) in the launcher,
  or with RA USERNAME and RA PASSWORD or RA TOKEN in its mod settings. The
  password is used once for a token, and only the token is kept, on that
  device. It uses the engine's POST and User-Agent
  (gen1recomp#3188). Earlier official unlocks in a save go once, then new
  ones earned with RA MODE on. Never hardcore, never rematch unlocks, never
  bonus or custom cart ones.
- **RA BADGES** in Recomp Achievements Online, on by default:
  RetroAchievements' badge pictures in the modern menu, unlock popup,
  pinned tracker and second screen, downloaded once per save from their
  public media server. Locked ones are dimmed. Without the add-on, or with
  the classic menus, nothing changes.
- For other mods (API 1.7.0): list() rows and unlocked events carry `loose` and
  `raGameId`, and unlocked events `raMode` (capability `ra_mode`). Rows
  carry `badge`, and `setBadges` supplies the pictures (capability
  `badges`). `promptSignIn` opens the sign-in screen for an add-on
  (capability `sign_in`).

### Upgrading
- Update both zips together if you use Recomp Achievements Online.
- 3.0.0 needs Gen1Recomp 0.4.35 or later, for the DS games (older engines
  won't load a mod that names them). On an older engine, keep 2.9.1 until
  you update.
- Unlocks earned before 3.0.0 through a rematch aren't marked as such,
  since there's no way to tell afterwards.

Everything else is unchanged from 2.9.1.

## 2.9.1

Field Notes and the achievements menu share the second screen properly.

### Fixed
- With Field Notes also on the second screen (and no Kanto Gear to keep them
  apart), the two flickered between each other, a tap could land in the
  wrong one, and closing the menu turned the display off under Field Notes.
  They now take turns: the one you opened last is in front, the other waits
  where you left it, and the display only goes off when the last one closes.

### New
- A **Field Notes** button at the bottom of the menu's list on the second
  screen switches to it, and Field Notes has a **TROPHIES** button back.
- Other mods can take turns the same way by carrying `ui/screenshare.lua`
  (docs/PROVIDER_API.md, section 8).

### Upgrading
- Update both zips together if you use Recomp Achievements Online.

Everything else is unchanged from 2.9.0.

## 2.9.0

The bottom screen was just sitting there. Pin it, track it, put it on the
other screen.

### New
- **Pins.** START on an achievement in the menu pins it, up to three. Pinned
  ones go to the top of every list, get a mark in the list, and show at the
  top right of the game with their progress (PINNED TRACKER). Earning one
  unpins it. Pins live in the ledger, so they ride in the save.
- **Second screen.** The menu on a second display, by touch: the AYN Thor's
  bottom screen, or the desktop companion window, in heavier text. Filter
  chips (Extras shows the Extra Credit ones with their own count), the list,
  an achievement's details with Pin, drag to scroll, and Close. With Kanto
  Gear installed it's the TROPHIES app in Gear's Silph Store (not Gear's own
  ACHIEVEMENTS, which are its stamps) and Close hands the screen back;
  without it, SECOND SCREEN turns it on and opening TROPHIES brings it back
  after Close. It waits its turn behind NaviPlay and Galar Rising's raid pad, and other mods can ask
  `secondScreenShown()` (docs/PROVIDER_API.md).

### Changed
- START in the menu pins instead of closing it. B still closes.

### Fixed
- Popups, progress notes and the tracker stay on the game where the engine
  trims it to fit the screen (seen on the AYN Thor), instead of hanging off
  its right edge.

### Upgrading
- Update both zips together if you use Recomp Achievements Online.

## 2.8.1

Small screens get their letters back.

### Fixed
- On some handhelds (seen on an Anbernic RG DS) the modern menu's smaller
  text lost strokes: "Collect every finite TM and HM" came out as "Collcct
  cvcry finitc TM and IIM". The game was drawing bigger than the screen and
  the picture was shrunk by dropping rows, which takes the thin lines out of
  smooth text.

### New
- MENU FONT option: AUTO (default), SMOOTH or PIXEL. PIXEL draws the modern
  menu and popups in the engine's Plain Pixel font at whole-pixel sizes,
  which survive the shrink. AUTO switches to it when the window is bigger
  than its screen or smooth text would be tiny.
- Menu text is placed on whole screen pixels on high-DPI screens.

## 2.8.0

Custom carts can bring their own list.

### New
- **Cart lists** (API 1.6.0). A mod in a custom cart can declare that cart's
  own main list (`declareCartList`), the way RetroAchievements has its own
  set for a hack. On that cart the list takes the RA list's place: the
  RA LIST tab becomes the list's own tab, the leaderboard card counts the
  list and goes on the cart's own board, and the base game's RA-linked
  achievements step aside. Bonus and other mods' achievements stay. Off its
  cart the list isn't shown at all.
- A cart list's entry can be earned by one of this mod's own checks
  (`uses`), so a hack's list doesn't have to re-check what plays like the
  base game. Entries can also carry RA's tags (`type`: progression,
  win_condition, missable).
- `cartList()` says which cart list is running.
- The leaderboard takes **Pokémon Pink** (`pokepink`, 564 points, 76
  achievements), the first cart list, under a new Custom carts section.

### Upgrading
- Update both zips together. Mods that add achievements don't need to
  change anything.

## 2.7.1

Link codes you can actually find.

### Changed
- Recomp Achievements Online: press **A** on the leaderboard card for your
  `/link` code. It asks the bot right away, no save needed, and A again
  hides it. Replaces SHOW LINK CODE, which wanted an option, a save and
  some patience. LINK CODE ON A is on by default.
- The card says what's happening: A: GET LINK CODE, GETTING CODE..., the
  code, or why it didn't work with A: TRY AGAIN. A linked save offers
  A: NEW LINK CODE.
- A brand new save shows SAVE AFTER /link next to its code, since its key
  is only kept once the game saves.
- API 1.5.0: addCardNote takes opts.onPress for the A button on the card.

### Upgrading
- Update both zips together; the add-on needs 2.7.1.

## 2.7.0

Online scores, for people who want them. The mod itself stays offline.

### New
- **Recomp Achievements Online** (`recomp_achievements_online`), an add-on
  in its own zip. With it installed, saving sends your leaderboard card
  and Extra Credit page to the board if they changed. The card shows
  ONLINE: SENT. With SHOW LINK CODE on it shows a code for `/link`, so the
  save's scores belong to your Discord account. Options: ONLINE SCORES,
  SEND EXTRA CREDIT, SHOW LINK CODE.
- `/link` on the Discord bot.
- The leaderboard Action no longer queues runs in one group, which could
  drop submissions that arrived together. Each run saves on top of the
  latest board and tries again if another one got there first.
- API 1.4.0: `extraCard()` and `addCardNote()`, which the add-on uses.
  Mods that add achievements don't need to change anything.

### Upgrading
- Nothing to do if you don't want online scores.
- For online scores, install both zips. A save you already sent by hand
  under your Discord account needs `/link` before the add-on can update
  that row.

## 2.6.4

Gym rematches, from Trainer Rematch or any mod that fights the same trainers.

### Fixed
- The Red gym challenges (Set mode, level cap) and the Blue type
  challenges only counted your first win against each leader. A rematch
  that keeps to the rules now counts too. Gold, Silver, Crystal and
  FireRed already worked this way.
- Blue's gym sweeps (every trainer and the leader in one visit) count
  rematches: beat the gym's trainers and then the leader again without
  leaving.
- Blue's gym sweeps also unlocked if you walked past the trainers and
  beat the leader, since the game marks the rest beaten when the leader
  falls. Wins are now counted fight by fight.
- Emerald and LeafGreen gym trainer achievements count once you've beaten
  every gym trainer again in rematches after the leader.

## 2.6.3

### Fixed
- A save synced to another device could show a different save ID there,
  so a score sent from that device made a second leaderboard row instead
  of updating the first. The ID is now kept in the save the first time the
  card is opened, and every device shows that one. The engine numbers
  playthroughs per device, which is what made the IDs drift.

### Upgrading
- Update on every device, then open the card on the device you've been
  submitting from first, and save. That keeps the ID your row already has.
- A duplicated save slot keeps the original's ID, so submitting both
  updates the same row.

## 2.6.2

Getting ready for the gen1recomp mod index.

### Fixed
- Golem on the slots, Triple seven and x24 Card Flip (Crystal) never
  unlocked while you played: they looked for the Gen 1 slot machine and
  card flip screens, and Gold, Silver and Crystal name theirs
  Gen2SlotMachine and Gen2CardFlip. Found with modkit gen2check.

### Changed
- The release zip has the mod's files at its root, the layout the mod
  index and the launcher's **Update** and **Versions** expect.
- The manifest declares `engine_internals`: the Gen 3 **CLASSIC MENU**
  borrows the game's window and font drawing.
- Every code comment rewritten to be shorter and plainer.

### Also
- `README.md` and `DIFFERENCES.md` now ship inside the mod folder.
- `tools/build_release.sh` runs modkit validate --strict and lint when
  `$G1R_ROOT` points at a Gen1Recomp checkout.

## 2.6.1

Fixes found while checking Shane McGovern's Emerald Lens fixes for the
same patterns here:

- Text from other mods is cut on whole characters, so a title with "é"
  near the limit can't end in half a character (LÖVE won't draw that),
  and stray non-UTF-8 bytes show as "?" instead of breaking the menu.
- Title, description and other limits count characters, not bytes, as
  the API docs say: a 30-letter accented title no longer gets refused.
- A `category` that isn't text (a number, say) falls back to GENERAL
  instead of making `register` throw.
- Gen 3 native menu: a word too long for a line (a URL in a mod's
  description) is cut to fit instead of running past the window.
- Gen 3: rewinding to a checkpoint also forgets flags set after it.

## 2.6.0

- **Extra Credit**, a second leaderboard for bonus and mod achievements.
  The leaderboard card has a new page (SELECT, then RIGHT) with one line
  per source, like `bonus 3/9 20` or `naviplay 12/25 85`, and an extra
  code. Each game gets a combined Extra Credit board plus one per mod.
- Submit it with the new Extra Credit form on the site or `/extra` on
  Discord. `/check game extra:all` (or `extra:bonus`, `extra:<mod>`) posts
  the top 3. Bot owners: deploy the worker and run the register script.
- The site has a Main board / Extra Credit switch, with a chip per mod.
- **A tab for each mod.** Every mod that adds achievements gets its own
  filter tab in the TROPHIES menu, next to FROM MODS. With only one such
  mod, its tab replaces FROM MODS.
- The manifest names this repo (`"github"`), so the Gen1Recomp launcher
  can offer updates from the Releases page.
- Mod API 1.3.0: `connect(mod, { tab = "NAVIPLAY" })` sets that tab's
  label (12 characters at most); without it the tab uses the mod's name.
  `ach.supports("provider_tabs")` checks for it.

## 2.5.0

- **CLASSIC MENU now works in every game.** Gold, Silver and Crystal get
  the text-box menu in their own frame and font. Ruby, Sapphire, Emerald,
  FireRed and LeafGreen get a menu drawn like the game's own: the blue
  help bar with button icons, the window frame you picked in OPTION, the
  game's font and cursor, the leaderboard card and the "how it's checked"
  page.
- The START menu row is **TROPHY** in Gen 1 as well as Gen 2. Their START
  boxes grow to fit the longest label, so TROPHIES made the Gen 1 menu a
  tile wider, which could upset other mods that change the START menu.

## 2.4.2

- **OPEN TROPHIES** in the mod's options (Mods manager): press A and the
  menu opens right there; B takes you back to the options.
- **START MENU ENTRY** option: turn it off to keep the TROPHIES row out of
  the START menu, for players whose START menu is replaced by another mod.
- Closing the menu no longer lets the same B press go through to the
  screen underneath.

## 2.4.1

- New **Missable** filter in the TROPHIES menu: every achievement
  RetroAchievements tags as missable (239 across the eleven games), so you
  can see what to grab before it's gone. Locked ones also say "Missable"
  in the list and on their details.

## 2.4.0

- **Ruby and Sapphire.** All 49 entries of each version's RetroAchievements
  list are tracked, so every Gen 3 game is covered (1003 entries across
  the eleven games). Loading a save you've been playing credits what it
  can prove: badges, rival and Wally battles, the Magma/Aqua story,
  legendaries, Trick House, gift Pokémon, Battle Tower records, contest
  ribbons, secret base decorations, berries and more.
- "Caught without a Master Ball" achievements read the ball the Pokémon
  is in, so a legendary caught earlier still counts if it isn't in one.
- New Discord command: `/check game` posts the top 3 for a game as a
  small embed in the channel.
- The leaderboard and the Discord bot accept Ruby and Sapphire scores.
  Bot owners: deploy the worker and run the register script again.

## 2.3.0

- **Emerald.** All 197 entries of the RetroAchievements list are tracked.
  Loading a save you've been playing credits what it can prove: badges,
  story, gifts, trades, Frontier symbols, Trainer Hill times, Master Rank
  contest ribbons, decorations, gym leader rematches and cleared areas.
- Emerald's "every trainer in the gym" achievements count wins before the
  Gym Leader, as in LeafGreen. The 30 area achievements ("find every item"
  and "defeat every trainer") are read from the game's map data and list
  the places they cover.
- A few Emerald moments leave nothing in the save, so they're counted
  while you play: Battle Tent prizes, the Blend Master, the clearance sale,
  a big Game Corner win, a 5x5 Cut, and stealing from rematch trainers.
  Each says how it's checked on its details page.
- Battle Frontier, Trainer Hill and secret-base battles are told apart
  from story battles, so a Frontier opponent can't count as a map trainer.
- The leaderboard and the Discord bot accept Emerald scores. Bot owners:
  deploy the worker and run the register script again.
- Ruby and Sapphire aren't covered yet; the mod doesn't load for them.

## 2.2.1

- Progress popups no longer come one after another for a single catch.
  Goals that count the same thing (the Pokédex 10, 50, 100 and the RA
  list's full Pokédex) show one card, for the nearest goal. Different
  things moving at once stack, up to three cards down the left side,
  instead of waiting in line.

## 2.2.0

- **Progress popups.** When an achievement with a goal moves along (your
  third Pokémon toward 50 in the Pokédex, a badge toward eight), a small
  see-through card shows it in the top-left corner for a couple of seconds:
  the name, "3 / 50" and a bar. It waits for any unlock popup to finish
  first, and a quick run of steps updates one card instead of stacking
  them. Big counters and "every trainer and item" areas only show each
  tenth of the way, hidden achievements stay hidden, and loading a save
  doesn't replay progress it already had. Turn it off with **PROGRESS
  POPUPS** in the mod's options.

## 2.1.1

- The START menu row is now **TROPHIES** (it was ACHIEVEMENTS in Gen 1
  and AWARDS in Gen 2). Gold, Silver and Crystal say **TROPHY**: their menu
  has room for 7 letters. In Gen 2 its MENU ACCOUNT
  help text is now short enough for the box ("Your trophies"); it used to
  run past the box and leave stray letters.
- Fixed: starting a New Game in Gold unlocked "Strong Very Much Be You!"
  (the Machine Part), and in Crystal the two Suicune sightings ("Life, the
  Universe, and Aurorae" and "Forest of Fate"). The game sets those flags in
  its opening script. Saves that got them that way have them taken back on
  load (moved to the save's quarantine list, not deleted), so they can be
  earned for real.

## 2.1.0

- **FireRed and LeafGreen.** All 189 entries of the RetroAchievements
  lists for the two games are tracked (61 + 128). Loading a save you've
  been playing credits everything it can prove (badges, story, gifts,
  trades, Trainer Tower records, Pokédex, cleared areas) in one WELCOME
  BACK popup, as with the other games.
- FireRed's eight "Set Mode" gym challenges are **Challenges** here, like
  the other games: OPTION > BATTLE STYLE set to SET, a party-size limit and
  a level cap. The two "solo" League runs count one Pokémon for every
  battle from Lorelei to the Champion.
- LeafGreen's "every trainer in the gym" achievements count wins before
  the Gym Leader, since the game marks the rest beaten once the leader
  falls. Its "every trainer and item" area achievements are read from the
  game's map data; each one lists the maps it covers.
- The leaderboard and the Discord bot accept FireRed and LeafGreen scores.
  Bot owners: deploy the worker and run the register script again.
- Ruby, Sapphire and Emerald aren't covered yet; the mod doesn't load
  for them.

## 2.0.2

- Wording only: the classic menu's "OFFICIAL" filter is now **RA LIST**,
  entries from the RetroAchievements lists say "FROM THE RA LIST" instead
  of "OFFICIAL RA SET", and the score card says "RA-list points only".
  Nothing here is official or endorsed by RetroAchievements, and the
  labels shouldn't suggest it. No changes to unlocks or saved progress.

## 2.0.1

- What RetroAchievements calls "Set Mode" is now labelled **Challenge** in
  the mod's own titles and notes, with what it means spelled out: set
  OPTION > BATTLE STYLE to SET (plus the level cap and any other limits).
  These achievements show a short reminder on their details page and the
  full rules on the "How it's checked" page. They are in a new CHALLENGE
  category. The checks themselves are unchanged.

## 2.0.0

- **Gold, Silver and Crystal.** All 260 entries of the RetroAchievements
  lists for the three games are tracked (72 + 75 + 113), plus 16 Gen 2
  bonus achievements. Existing saves are credited when they load, as in
  Gen 1. See docs/COVERAGE.md for how each one is checked.
- The menu, popups, unlock sound, themes and leaderboard card work the
  same on Gen 2. The START menu entry is called AWARDS there, because
  Gen 2's menu is narrower. CLASSIC MENU and the Classic GB popups stay
  Gen 1 only.
- The leaderboard, its issue form and the Discord bot accept Gold, Silver
  and Crystal scores.
- Gen 2 reports each battle twice; the mod counts it once.

## 1.7.0

- The achievements menu now fills the whole window, landscape or portrait,
  and resizes with it. On a phone held upright the list and details stack
  vertically and stop above the on-screen pad. It also respects notches
  and rounded corners the system reports.
- MENU SIZE option: Full Screen (default) or Game Area, the 1.6.0 size.

## 1.6.0

- Unlock popups now come in three styles (POPUP STYLE option): Modern, a
  banner in your chosen theme (the new default); Corner, a small card in
  the top-right corner that stays out of the way; and Classic GB, the
  Game Boy text box from earlier versions.
- The Game Boy palette is now the default theme. MENU THEME is now just
  THEME, since it colours the popups too.

## 1.5.0

- New bonus achievement, **Show and Tell** (1 point): open your leaderboard
  card. Sharing it is optional. Like the other bonus achievements it
  isn't from the RetroAchievements list, so it doesn't change leaderboard
  points, and the BONUS ACHIEVEMENTS option turns it off.
- MENU THEME option with five palettes: Gruvbox Dark (the new default),
  Gruvbox Light, Nord, Midnight (the 1.4.0 look) and Game Boy. Each game
  still gets its own accent colour, picked from the palette.

## 1.4.0

- New achievements menu: a list with the selected achievement's details
  beside it, filter chips, progress bars and rings, and a leaderboard card
  and About page on SELECT. It's drawn at your window's resolution and
  sized for any screen shape, ready for the Gen 2 and Gen 3 games later;
  each game gets its own accent colour.
- The old Game Boy text-box menu is still there: turn on CLASSIC MENU.
- Hold UP or DOWN to scroll the list.
- Unlock popups now always draw on top of the menu.

## 1.3.0

- Unlock sound: a short Game Boy-style jingle plays as each popup appears
  (a lower one for WELCOME BACK). It follows the game's SFX VOL, plays
  even with popups switched off, and can be turned off with the new
  UNLOCK SOUND option. The jingle is generated by the mod; no sound files
  are copied from the games.

## 1.2.0

- The leaderboard card has a TIME line: your in-game play time when you
  reached your current score (your latest official unlock), not the time
  now, so playing on after maxing out doesn't cost you. On equal points
  the leaderboard ranks the shorter time higher.
- Each unlock now records the play time it happened at. Achievements
  earned with 1.1.0 have no time, so the card uses your current play time
  for them.
- Check codes are now "v2" and include the time. 1.1.0 cards (no TIME line)
  are still accepted; they rank after timed scores with the same points.
- API 1.2.0: `leaderboardCard().time` (minutes) and
  `officialTotals().reachedAt` (seconds).

## 1.1.0

- Leaderboard card: press SELECT in the achievements browser to see your
  trainer name, official points, a save ID and a check code. Enter them in
  the project's GitHub issue form to appear on the leaderboard page. The
  mod itself still never goes online.
- The leaderboard bot filters offensive trainer names, and each row on the
  page has a Report link.
- Optional Discord bot: players can submit with `/score` instead of a
  GitHub issue.
- Credits moved to the second SELECT page (press RIGHT).
- API 1.1.0 adds `officialTotals()` and `leaderboardCard()`.

## 1.0.0

First public release. Red, Blue and Yellow.

- All 259 official RetroAchievements entries for Red (93), Blue (90) and
  Yellow (76) are tracked by detectors written for Gen1Recomp. See
  `docs/COVERAGE.md` for how each one is checked.
- Official titles, descriptions, points and author credits are shown in the
  browser and popups.
- Bonus achievements made for this mod (Pokédex milestones, trainer wins and
  more). They can be switched off with the BONUS ACHIEVEMENTS option.
- Existing saves, including cartridge saves imported into Gen1Recomp, are
  credited for everything provable from the save when they load, with a
  single "WELCOME BACK" popup.
- An ACHIEVEMENTS entry in the START menu opens the browser: filters, a
  detail page, an ABOUT page per achievement, credits on SELECT, and
  scrolling for long titles.
- Progress is stored in your save, so it follows Save Sync and rolls back
  with older saves.
- Public provider API v1.0.0 lets other mods add their own achievements. See
  `docs/PROVIDER_API.md`.

-- ui/modern.lua
-- The modern achievements menu: the list on the left and the selected
-- achievement on the right, in smooth text at the window's resolution.
-- It also draws the modern and corner unlock popups and progress notes.
--
-- The screen is still a normal state on the game's stack, so it takes
-- input and hides the world like any menu, but its draw() only blanks the
-- game frame. The real drawing happens on render.hud, which runs after
-- the frame is scaled and passes the game's rectangle in window pixels.
-- Every gen's engine calls it that way, so one menu works on Gen 1, 2 and
-- 3; only the accent colour changes.
--
-- Everything is sized from u, one Game Boy pixel at the current scale, so
-- the layout keeps its shape in any window.
-- ------------------

local Modern = {}

-- ------------------ look
-- Each palette names its surfaces, text shades and a set of hues. The
-- game's accent comes from the hues (Modern.GAME_HUE), so every palette
-- has its own red, blue, yellow and so on.
local function hex(h, a)
  return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255,
           tonumber(h:sub(6, 7), 16) / 255, a or 1 }
end

Modern.THEMES = {
  -- https://github.com/morhetz/gruvbox (dark, hard contrast background)
  gruvbox_dark = {
    label = "GRUVBOX DARK",
    backdrop = hex("#1d2021"), panel = hex("#282828"), raised = hex("#3c3836"),
    track = hex("#3c3836"), border = hex("#504945"),
    text = hex("#ebdbb2"), muted = hex("#bdae93"), faint = hex("#928374"),
    earned = hex("#fabd2f"), progress = hex("#b8bb26"), onAccent = hex("#1d2021"),
    hues = { red = hex("#fb4934"), blue = hex("#83a598"), yellow = hex("#fabd2f"),
             green = hex("#b8bb26"), aqua = hex("#8ec07c"), orange = hex("#fe8019"),
             purple = hex("#d3869b"), gray = hex("#a89984") },
  },
  gruvbox_light = {
    label = "GRUVBOX LIGHT",
    backdrop = hex("#f9f5d7"), panel = hex("#f2e5bc"), raised = hex("#ebdbb2"),
    track = hex("#d5c4a1"), border = hex("#bdae93"),
    text = hex("#3c3836"), muted = hex("#665c54"), faint = hex("#928374"),
    earned = hex("#b57614"), progress = hex("#79740e"), onAccent = hex("#f9f5d7"),
    hues = { red = hex("#9d0006"), blue = hex("#076678"), yellow = hex("#b57614"),
             green = hex("#79740e"), aqua = hex("#427b58"), orange = hex("#af3a03"),
             purple = hex("#8f3f71"), gray = hex("#7c6f64") },
  },
  midnight = {
    label = "MIDNIGHT",
    backdrop = { 0.05, 0.06, 0.08, 1 }, panel = { 0.10, 0.11, 0.14, 1 }, raised = { 0.15, 0.16, 0.20, 1 },
    track = { 0.18, 0.19, 0.23, 1 }, border = { 0.30, 0.32, 0.38, 1 },
    text = { 0.94, 0.95, 0.97, 1 }, muted = { 0.64, 0.67, 0.74, 1 }, faint = { 0.42, 0.45, 0.52, 1 },
    earned = { 0.98, 0.80, 0.30, 1 }, progress = { 0.46, 0.85, 0.56, 1 }, onAccent = { 0.06, 0.07, 0.09, 1 },
    hues = { red = { 0.93, 0.34, 0.31 }, blue = { 0.36, 0.56, 0.96 }, yellow = { 0.98, 0.80, 0.26 },
             green = { 0.40, 0.78, 0.45 }, aqua = { 0.45, 0.80, 0.92 }, orange = { 0.95, 0.42, 0.24 },
             purple = { 0.72, 0.55, 0.92 }, gray = { 0.70, 0.74, 0.80 } },
  },
  -- https://www.nordtheme.com
  nord = {
    label = "NORD",
    backdrop = hex("#2e3440"), panel = hex("#3b4252"), raised = hex("#434c5e"),
    track = hex("#434c5e"), border = hex("#4c566a"),
    text = hex("#eceff4"), muted = hex("#d8dee9"), faint = hex("#8f9bb3"),
    earned = hex("#ebcb8b"), progress = hex("#a3be8c"), onAccent = hex("#2e3440"),
    hues = { red = hex("#bf616a"), blue = hex("#81a1c1"), yellow = hex("#ebcb8b"),
             green = hex("#a3be8c"), aqua = hex("#88c0d0"), orange = hex("#d08770"),
             purple = hex("#b48ead"), gray = hex("#d8dee9") },
  },
  -- the original Game Boy's four greens
  gameboy = {
    label = "GAME BOY",
    backdrop = hex("#9bbc0f"), panel = hex("#8bac0f"), raised = hex("#7c9c0e"),
    track = hex("#7c9c0e"), border = hex("#306230"),
    text = hex("#0f380f"), muted = hex("#306230"), faint = hex("#306230"),
    earned = hex("#0f380f"), progress = hex("#306230"), onAccent = hex("#9bbc0f"),
    hues = { red = hex("#0f380f"), blue = hex("#0f380f"), yellow = hex("#0f380f"),
             green = hex("#0f380f"), aqua = hex("#0f380f"), orange = hex("#0f380f"),
             purple = hex("#0f380f"), gray = hex("#306230") },
  },
}
Modern.THEME_ORDER = { "gameboy", "gruvbox_dark", "gruvbox_light", "nord", "midnight" }
Modern.DEFAULT_THEME = "gameboy"

-- Which hue each game uses as its accent.
Modern.GAME_HUE = {
  red = "red", blue = "blue", yellow = "yellow", green = "green",
  gold = "yellow", silver = "gray", crystal = "aqua",
  ruby = "red", sapphire = "blue", emerald = "green",
  firered = "orange", leafgreen = "green",
  heartgold = "yellow", soulsilver = "gray", black = "gray", white = "aqua",
}

-- The colours in use, filled from the chosen palette by Modern.apply.
local C = {}
-- "smooth" or "pixel", also set by Modern.apply (see the text section)
local fontMode = "smooth"
local shrink = 1 -- Modern.shrinkRatio(), read once per draw by Modern.apply

-- font: the MENU FONT option, resolved for u (see Modern.resolveFont).
function Modern.apply(name, fontChoice, u)
  -- resolveFont is defined further down; this also runs once at load
  if Modern.resolveFont then
    shrink = Modern.shrinkRatio()
    fontMode = Modern.resolveFont(fontChoice, u)
  end
  local theme = Modern.THEMES[name] or Modern.THEMES[Modern.DEFAULT_THEME]
  for k, v in pairs(theme) do C[k] = v end
  return theme
end
Modern.apply(Modern.DEFAULT_THEME)

function Modern.accent(game)
  return C.hues[Modern.GAME_HUE[game or ""] or "yellow"] or C.earned
end

-- For callers that want a game's colour outside a palette.
Modern.ACCENTS = {}
for game, hue in pairs(Modern.GAME_HUE) do Modern.ACCENTS[game] = Modern.THEMES.midnight.hues[hue] end

-- Matches the choices in the leaderboard form's Game field.
Modern.SHORT_NAMES = {
  red = "Red", blue = "Blue", yellow = "Yellow", green = "Green", gold = "Gold", silver = "Silver",
  crystal = "Crystal", ruby = "Ruby", sapphire = "Sapphire", emerald = "Emerald",
  firered = "FireRed", leafgreen = "LeafGreen",
  heartgold = "HeartGold", soulsilver = "SoulSilver", black = "Black", white = "White",
}

Modern.GAME_NAMES = {
  red = "Pokémon Red", blue = "Pokémon Blue", yellow = "Pokémon Yellow", green = "Pokémon Green",
  gold = "Pokémon Gold", silver = "Pokémon Silver", crystal = "Pokémon Crystal",
  ruby = "Pokémon Ruby", sapphire = "Pokémon Sapphire", emerald = "Pokémon Emerald",
  firered = "Pokémon FireRed", leafgreen = "Pokémon LeafGreen",
  heartgold = "Pokémon HeartGold", soulsilver = "Pokémon SoulSilver",
  black = "Pokémon Black", white = "Pokémon White",
}

-- The backdrop as 0xRRGGBB, for the second screen's bars.
function Modern.backdropHex()
  local c = C.backdrop or { 0, 0, 0 }
  local function b(v) return math.max(0, math.min(255, math.floor((v or 0) * 255 + 0.5))) end
  return b(c[1]) * 65536 + b(c[2]) * 256 + b(c[3])
end

-- Filter names for this menu, same ids as Browser's filters.
Modern.FILTER_LABELS = {
  all = "All", earned = "Earned", missing = "Missing", progress = "In progress", missable = "Missable",
  official = "RA list", bonus = "Bonus", mods = "From mods", archived = "Archived",
  reference = "RA reference",
}

local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.07

-- ------------------ drawing helpers
local G -- love.graphics, bound when drawing

local function color(c, alpha)
  G.setColor(c[1], c[2], c[3], alpha or c[4] or 1)
end

-- ------------------ text
-- SMOOTH is LÖVE's own face at whatever size u gives. PIXEL is the engine's
-- Plain Pixel (assets/fonts/plainpixel, CC-BY 4.0, Douglas Vautour), the face
-- its own TTF text mode uses, only at whole multiples of its 15px design em
-- in real screen pixels so every stroke is a whole pixel wide.
-- PIXEL is for screens that get the picture shrunk to fit: some handhelds
-- render the window larger than the panel and drop rows to scale it down,
-- which takes the thin strokes out of smooth text ("Collcct cvcry ... IIM").
-- Pixel strokes are thick enough to survive that. AUTO picks PIXEL when the
-- window is bigger than the screen it's on, or when smooth text would be
-- tiny.
local PIXEL_FONT = "assets/fonts/plainpixel/PlainPixel-Regular.ttf"
local PIXEL_EM = 15
local fonts = {}

-- Screen pixels per LÖVE unit; 1 except on high-DPI windows (Android).
local onCanvas = false -- Modern.drawSecond: a 1:1 canvas, not the window
-- Modern.drawSecond: thicken text by printing it twice a pixel apart. There's
-- no bold face to load, and the second screen is scaled up and read at arm's
-- length, where the plain weight looked thin.
local thick = false
local function dpi()
  if onCanvas then return 1 end
  local d = G and G.getDPIScale and G.getDPIScale() or 1
  return (type(d) == "number" and d > 0) and d or 1
end

-- How much the display shrinks the window: 1 when it shows every pixel,
-- 2/3 for a 960x720 window on a 640x480 screen.
function Modern.shrinkRatio()
  local w = love and love.window
  local g = love and love.graphics
  if not (w and w.getDesktopDimensions and g and g.getPixelDimensions) then return 1 end
  local okD, dw, dh = pcall(w.getDesktopDimensions)
  local okP, pw, ph = pcall(g.getPixelDimensions)
  if not (okD and okP and dw and dh and pw and ph) or dw <= 0 or dh <= 0 or pw <= 0 or ph <= 0 then
    return 1
  end
  return math.min(1, dw / pw, dh / ph)
end

-- Whether the window draws more pixels than its display shows.
function Modern.shrunk()
  return Modern.shrinkRatio() < 0.98
end

-- choice: the MENU FONT option ("auto", "smooth", "pixel"); u: one Game Boy
-- pixel in LÖVE units for the thing being drawn.
function Modern.resolveFont(choice, u)
  if choice == "pixel" or choice == "smooth" then return choice end
  if Modern.shrunk() then return "pixel" end
  -- the menu's small text, in screen pixels
  if 4.6 * (u or 1) * dpi() < 11 then return "pixel" end
  return "smooth"
end

local function smoothFont(px)
  px = math.max(6, math.floor(px + 0.5))
  if not fonts[px] then fonts[px] = G.newFont(px) end
  return fonts[px]
end

-- Plain Pixel's line box is twice its letters (28px at 15: a cap height of
-- 11 and a descent of 3 sit inside 7px of air above and 10 below), so the
-- layout uses the letters instead: top is the air to skip, height what's left.
local PIXEL_CAP, PIXEL_DESCENT = 11, 3
local pixelMetrics = setmetatable({}, { __mode = "k" })

-- A font's line height for layout.
local function fh(f)
  local m = pixelMetrics[f]
  return m and m.height or f:getHeight()
end

local function font(px)
  if fontMode ~= "pixel" then return smoothFont(px) end
  local d = dpi()
  -- rounds up a little early, so headings stay bigger than body text; and
  -- on a shrunk screen every stroke stays at least one pixel after the shrink
  local k = math.max(1, math.floor(px * d / PIXEL_EM + 0.7),
                     math.ceil(1 / shrink - 0.01))
  local key = ("pixel%d@%g"):format(k, d)
  if fonts[key] == nil then
    -- size in units, rasterised at exactly PIXEL_EM * k screen pixels
    local ok, f = pcall(G.newFont, PIXEL_FONT, PIXEL_EM * k / d, "mono", d)
    if ok and f then
      pcall(f.setFilter, f, "nearest", "nearest")
      -- Plain Pixel has no … or dashes, and RA titles can have anything, so
      -- missing letters come from the smooth face at the same size
      pcall(f.setFallbacks, f, smoothFont(PIXEL_EM * k / d))
      pixelMetrics[f] = { top = f:getAscent() - PIXEL_CAP * k / d,
                          height = (PIXEL_CAP + PIXEL_DESCENT) * k / d }
      fonts[key] = f
    else
      fonts[key] = false -- a trimmed build without the file: stay smooth
    end
  end
  return fonts[key] or smoothFont(px)
end

-- Draw positions land on whole screen pixels, so a glyph texel maps to one
-- pixel even when a unit is 1.5 of them.
local function snap(v)
  local d = dpi()
  return math.floor(v * d + 0.5) / d
end

local function text(f, s, x, y, c, alpha)
  G.setFont(f)
  color(c, alpha)
  local m = pixelMetrics[f]
  G.print(s, snap(x), snap(y - (m and m.top or 0)))
  if thick then G.print(s, snap(x) + 1, snap(y - (m and m.top or 0))) end
end

local function textRight(f, s, right, y, c)
  text(f, s, right - f:getWidth(s), y, c)
end

-- Cuts a string to `width` pixels, ending in …
function Modern.ellipsize(f, s, width)
  s = tostring(s or "")
  if f:getWidth(s) <= width then return s end
  local chars = {}
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
  local lo, hi = 0, #chars
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if f:getWidth(table.concat(chars, "", 1, mid) .. "…") <= width then lo = mid else hi = mid - 1 end
  end
  return table.concat(chars, "", 1, lo) .. "…"
end

local function wrap(f, s, width)
  local _, lines = f:getWrap(tostring(s or ""), width)
  return lines or { s }
end

local function rrect(mode, x, y, w, h, r, c, alpha)
  color(c, alpha)
  G.rectangle(mode, x, y, w, h, r, r)
end

local function bar(x, y, w, h, frac, c)
  rrect("fill", x, y, w, h, h / 2, C.track)
  frac = math.max(0, math.min(1, frac or 0))
  if frac > 0 then rrect("fill", x, y, math.max(h, w * frac), h, h / 2, c) end
end

-- RetroAchievements' badge art, when an add-on hands us a source (the
-- online add-on downloads them; this mod never goes online). Returns a
-- drawable or nil, and nil means the plain icons below.
Modern.badgeSource = nil

function Modern.badgeImage(badge)
  if not (badge and Modern.badgeSource) then return nil end
  local ok, img = pcall(Modern.badgeSource, tostring(badge))
  if not ok then return nil end
  if type(img) == "userdata" or (type(img) == "table" and type(img.getWidth) == "function") then
    return img
  end
  return nil
end

-- A badge in the icon's place: full colour when earned, dimmed when not,
-- with progress as a bar along its foot and a slash when archived.
local function badgeIcon(img, cx, cy, r, row)
  local s = r * 2
  local x, y = cx - r, cy - r
  local iw, ih = img:getWidth(), img:getHeight()
  local earned = row.unlocked and not row.archived
  G.setColor(1, 1, 1, earned and 1 or 0.35)
  G.draw(img, x, y, 0, s / iw, s / ih)
  G.setLineWidth(math.max(1, r * 0.1))
  rrect("line", x, y, s, s, r * 0.18, earned and C.earned or C.faint)
  if row.archived then
    color(C.faint)
    G.setLineWidth(math.max(1, r * 0.22))
    G.line(x + s * 0.15, y + s * 0.85, x + s * 0.85, y + s * 0.15)
  elseif not earned and row.goal and (row.progress or 0) > 0 then
    local frac = math.min(1, row.progress / row.goal)
    rrect("fill", x, y + s - r * 0.3, s, r * 0.3, 0, C.track)
    rrect("fill", x, y + s - r * 0.3, s * frac, r * 0.3, 0, C.progress)
  end
end

-- Status icon: a gold disc with a tick when earned, a ring when locked, a
-- part-filled ring for progress, a slashed ring when archived.
local function icon(cx, cy, r, row)
  G.setLineWidth(math.max(1, r * 0.22))
  local img = not row.reference and Modern.badgeImage(row.badge)
  if img then return badgeIcon(img, cx, cy, r, row) end
  if row.reference then
    color(C.faint); G.circle("fill", cx, cy, r * 0.35)
    return
  end
  if row.unlocked and not row.archived then
    color(C.earned); G.circle("fill", cx, cy, r)
    color(C.onAccent)
    G.setLineWidth(math.max(1.5, r * 0.28))
    G.line(cx - r * 0.45, cy + r * 0.02, cx - r * 0.12, cy + r * 0.35, cx + r * 0.48, cy - r * 0.32)
    return
  end
  color(C.faint); G.circle("line", cx, cy, r)
  if row.archived then
    G.line(cx - r * 0.6, cy + r * 0.6, cx + r * 0.6, cy - r * 0.6)
  elseif row.goal and (row.progress or 0) > 0 then
    local frac = math.min(1, row.progress / row.goal)
    color(C.progress)
    G.arc("line", "open", cx, cy, r, -math.pi / 2, -math.pi / 2 + frac * math.pi * 2, 24)
  end
end

-- A button cap: a rounded box with a label, or direction triangles.
local function keycap(x, y, h, label, f)
  local w
  if label == "updown" or label == "leftright" then w = h * 1.25 else w = math.max(h, f:getWidth(label) + h * 0.6) end
  G.setLineWidth(math.max(1, h * 0.07))
  rrect("line", x, y, w, h, h * 0.25, C.faint)
  color(C.muted)
  local cx, cy, s = x + w / 2, y + h / 2, h * 0.18
  if label == "updown" then
    G.polygon("fill", cx - s, cy - s * 0.4, cx + s, cy - s * 0.4, cx, cy - s * 1.6)
    G.polygon("fill", cx - s, cy + s * 0.4, cx + s, cy + s * 0.4, cx, cy + s * 1.6)
  elseif label == "leftright" then
    G.polygon("fill", cx - s * 0.4, cy - s, cx - s * 0.4, cy + s, cx - s * 1.6, cy)
    G.polygon("fill", cx + s * 0.4, cy - s, cx + s * 0.4, cy + s, cx + s * 1.6, cy)
  else
    G.setFont(f)
    local m = pixelMetrics[f]
    G.print(label, snap(cx - f:getWidth(label) / 2), snap(cy - fh(f) / 2 - (m and m.top or 0)))
  end
  return w
end

local function dateOf(at)
  local ok, s = pcall(os.date, "%b %d, %Y", at)
  return ok and s or nil
end

-- What the side panel says about where an achievement comes from.
function Modern.origin(row)
  if row.reference then return "RetroAchievements list entry (reference)" end
  if row.listed then
    local miss = row.raType == "missable" and " · Missable" or ""
    return "From " .. tostring(row.listTitle or "this cart") .. "'s own list" .. miss
  end
  if row.source == "core" and row.official then
    local by = row.author and row.author ~= "" and (" · by " .. row.author) or ""
    local miss = row.raType == "missable" and " · Missable" or ""
    return "From the RetroAchievements list" .. miss .. by
  end
  if row.source == "core" then return "Bonus achievement (not from RetroAchievements)" end
  return "Added by the " .. tostring(row.providerName or row.provider or "?") .. " mod"
end

-- The "How it's checked" text for a row.
function Modern.howChecked(row)
  if row.listed then
    return "Part of " .. tostring(row.listTitle or "this cart") .. "'s own list, checked by the "
      .. tostring(row.providerName or row.provider) .. " mod." .. (row.note and ("\n\n" .. row.note) or "")
  elseif row.source ~= "core" then return "Checked by the " .. tostring(row.providerName or row.provider) .. " mod."
  elseif row.fidelity == "interpretation" then
    return "A close local version of the RetroAchievements goal, adapted for Gen1Recomp." .. (row.note and ("\n\n" .. row.note) or "")
  elseif row.official and row.note then
    -- rules first for challenges, since they're what the player needs
    return row.note .. "\n\nChecked by this mod with its own logic."
  elseif row.official then
    return "Checked by this mod from your save and gameplay, with its own logic written for Gen1Recomp."
  end
  return "A bonus achievement made for this mod." .. (row.note and ("\n\n" .. row.note) or "")
end

function Modern.status(row)
  if row.reference then return row.tracked and "Tracked here" or "Not tracked yet", C.muted end
  if row.archived then return "Archived", C.muted end
  if row.unlocked then return row.how == "backfill" and "Earned · from your save" or "Earned", C.earned end
  if row.goal and (row.progress or 0) > 0 then
    return row.pinned and "Pinned · in progress" or "In progress", C.progress
  end
  if row.pinned then return "Pinned", C.progress end
  return "Locked", C.faint
end

-- ------------------ layout
-- The menu fills the whole window, landscape or portrait, minus any notch
-- or rounded-corner insets the OS reports. It uses the game's rectangle
-- instead if the engine didn't pass the window size.
function Modern.region(vp, size)
  local W, H = tonumber(vp.width), tonumber(vp.height)
  if size == "game" or not (W and H and W > 0 and H > 0) then
    return vp.gameX or 0, vp.gameY or 0, vp.gameWidth or 160, vp.gameHeight or 144
  end
  local x, y = 0, 0
  local win = love.window
  if win and win.getSafeArea then
    local ok, sx, sy, sw, sh = pcall(win.getSafeArea)
    if ok and sw and sh and sw > 0 and sh > 0 and sw <= W and sh <= H then
      x, y, W, H = sx, sy, sw, sh
    end
  end
  return x, y, W, H
end

-- Height of the on-screen pad in portrait, following the engine's own
-- defaultLayout (src/core/TouchControls.lua).
function Modern.deckHeight(ww, wh)
  local dpadW = math.min(180, math.min(ww, wh) * 0.34)
  local lrH = dpadW * 0.56 * 0.5
  return math.floor(dpadW * 0.12 + dpadW + lrH * 1.4 + wh * 0.09 + 6)
end

-- One Game Boy pixel of layout: the game's own scale, so text matches the
-- game, but capped so the menu always fits.
function Modern.unit(vp, W, H)
  local gw, gh = vp.gameWidth or W, vp.gameHeight or H
  local u = math.min(gw / 160, gh / 144)
  return math.max(0.5, math.min(u, W / 150, H / 128))
end

-- ------------------ popups
-- Where popups go: the part of the game that's actually on screen. The
-- engine can trim the game's rectangle to fit (seen on the AYN Thor), and
-- then hands render.hud both: gameX.. is the whole rectangle and viewX.. the
-- part you see. Its own corner UI sits in the view, so ours does too. The
-- scale u still comes from the whole rectangle, so text matches the game.
function Modern.visible(vp)
  local x, y = vp.gameX or 0, vp.gameY or 0
  local w, h = vp.gameWidth or 160, vp.gameHeight or 144
  local u = math.min(w / 160, h / 144)
  local vx, vy, vw, vh = tonumber(vp.viewX), tonumber(vp.viewY), tonumber(vp.viewWidth), tonumber(vp.viewHeight)
  if vx and vy and vw and vh and vw > 0 and vh > 0 then
    local x2, y2 = math.min(x + w, vx + vw), math.min(y + h, vy + vh)
    local nx, ny = math.max(x, vx), math.max(y, vy)
    if x2 - nx > 0 and y2 - ny > 0 then x, y, w, h = nx, ny, x2 - nx, y2 - ny end
  end
  return x, y, w, h, u
end

-- Unlock popups in the menu's style; ui/toast.lua decides when.
-- c: { kind = "unlock" | "summary" | "more", title, points }
-- shown: how far it has slid in, 0..1
-- opts: { style = "modern" | "corner", theme = palette name, game = game id,
--         font = the MENU FONT option }
function Modern.drawToast(c, shown, vp, opts)
  G = love.graphics
  local x0, y0, W, H, u = Modern.visible(vp)
  Modern.apply(opts.theme, opts.font, u)
  local accent = Modern.accent(opts.game)
  local heading = c.kind == "summary" and "Welcome back" or c.kind == "more" and "More achievements"
    or "Achievement unlocked"
  local pts = (c.points or 0) > 0 and ("+" .. c.points) or ""
  local ease = 1 - (1 - shown) * (1 - shown)

  G.push("all")
  G.setScissor(x0, y0, W, H)
  if opts.style == "corner" then
    -- corner: a small card that slides in at the top right
    local fTitle, fTiny = font(4.4 * u), font(3.6 * u)
    local pad, r = 2.6 * u, 3.4 * u
    local w = math.floor(W * 0.46)
    local h = pad * 2 + fh(fTiny) + fh(fTitle)
    local x = x0 + W - 3 * u - w + (1 - ease) * (w + 4 * u)
    local y = y0 + 3 * u
    rrect("fill", x, y, w, h, 2.5 * u, C.panel, 0.96)
    G.setLineWidth(math.max(1, 0.3 * u))
    rrect("line", x, y, w, h, 2.5 * u, C.border)
    icon(x + pad + r, y + h / 2, r, { unlocked = true, badge = c.badge })
    local tx = x + pad * 2 + r * 2
    local ptsW = pts ~= "" and fTiny:getWidth(pts) + 1.5 * u or 0
    text(fTiny, heading, tx, y + pad, C.faint)
    if pts ~= "" then textRight(fTiny, pts, x + w - pad, y + pad, accent) end
    text(fTitle, Modern.ellipsize(fTitle, c.title or "", x + w - pad - tx), tx, y + pad + fh(fTiny), C.text)
  else
    -- modern: a banner that slides down across the top
    local fTitle, fSmall = font(5.6 * u), font(4.2 * u)
    local pad, r = 4 * u, 5 * u
    local w = W - 8 * u
    local h = pad * 2 + fh(fSmall) + fh(fTitle) * 1.1
    local x = x0 + 4 * u
    local y = y0 + 4 * u - (1 - ease) * (h + 6 * u)
    rrect("fill", x, y, w, h, 3 * u, C.panel, 0.97)
    G.setLineWidth(math.max(1, 0.3 * u))
    rrect("line", x, y, w, h, 3 * u, C.border)
    rrect("fill", x, y + 2.5 * u, 1.2 * u, h - 5 * u, 0.6 * u, accent)
    icon(x + pad + r, y + h / 2, r, { unlocked = true, badge = c.badge })
    local tx = x + pad * 2 + r * 2
    local right = x + w - pad
    if pts ~= "" then
      local pw = fSmall:getWidth(pts) + 4 * u
      local ph = fh(fSmall) + 1.6 * u
      rrect("fill", right - pw, y + (h - ph) / 2, pw, ph, ph / 2, accent)
      text(fSmall, pts, right - pw + 2 * u, y + (h - ph) / 2 + 0.8 * u, C.onAccent)
      right = right - pw - 3 * u
    end
    text(fSmall, heading, tx, y + pad, C.faint)
    text(fTitle, Modern.ellipsize(fTitle, c.title or "", right - tx), tx, y + pad + fh(fSmall), C.text)
  end
  G.pop()
end

-- A progress note: a small see-through card at the top left with
-- "3 / 50" and a bar, for a moment after an achievement moves along.
function Modern.drawProgress(c, shown, vp, opts)
  G = love.graphics
  local x0, y0, W, H, u = Modern.visible(vp)
  Modern.apply(opts.theme, opts.font, u)
  local accent = Modern.accent(opts.game)
  local ease = 1 - (1 - shown) * (1 - shown)
  local fTitle, fTiny = font(3.9 * u), font(3.3 * u)
  local pad, r = 2.2 * u, 2.8 * u
  local w = math.floor(W * 0.42)
  local barH = math.max(2, 1.1 * u)
  local h = pad * 2 + fh(fTitle) + barH + 1.4 * u
  local x = x0 + 3 * u - (1 - ease) * (w + 4 * u)
  local y = y0 + 3 * u + ((opts.slot or 1) - 1) * (h + 1.5 * u)
  local count = c.unit == "PCT" and (("%d%%"):format(c.value)) or ("%d / %d"):format(c.value, c.goal)
  G.push("all")
  G.setScissor(x0, y0, W, H)
  rrect("fill", x, y, w, h, 2.2 * u, C.panel, 0.72 * ease)
  local frac = c.goal > 0 and math.min(1, c.value / c.goal) or 0
  local cx, cy = x + pad + r, y + h / 2
  G.setLineWidth(math.max(1, r * 0.3))
  color(C.faint, 0.8); G.circle("line", cx, cy, r)
  color(accent)
  if frac > 0 then G.arc("line", "open", cx, cy, r, -math.pi / 2, -math.pi / 2 + frac * math.pi * 2, 24) end
  local tx = x + pad * 2 + r * 2
  local right = x + w - pad
  local cw = fTiny:getWidth(count)
  text(fTiny, count, right - cw, y + pad + (fh(fTitle) - fh(fTiny)) / 2, accent)
  text(fTitle, Modern.ellipsize(fTitle, c.title or "", right - cw - 2 * u - tx), tx, y + pad, C.text, 0.95)
  bar(tx, y + pad + fh(fTitle) + 0.8 * u, right - tx, barH, frac, accent)
  G.pop()
end

-- The tracker: pinned achievements in small see-through cards at the top
-- right, for as long as they're pinned. Same card as a progress note; one
-- with no count shows its description where the bar goes.
-- rows: Engine:pinnedRows(); opts as drawProgress.
function Modern.drawTracker(rows, vp, opts)
  if not rows or #rows == 0 then return end
  G = love.graphics
  local x0, y0, W, H, u = Modern.visible(vp)
  Modern.apply(opts.theme, opts.font, u)
  local accent = Modern.accent(opts.game)
  local fTitle, fTiny = font(3.9 * u), font(3.3 * u)
  local pad, r = 2.2 * u, 2.8 * u
  local w = math.floor(W * 0.42)
  local barH = math.max(2, 1.1 * u)
  local h = pad * 2 + fh(fTitle) + math.max(barH + 1.4 * u, fh(fTiny) + 0.6 * u)
  local x = x0 + W - w - 3 * u
  G.push("all")
  G.setScissor(x0, y0, W, H)
  for i, row in ipairs(rows) do
    local y = y0 + 3 * u + (i - 1) * (h + 1.5 * u)
    rrect("fill", x, y, w, h, 2.2 * u, C.panel, 0.72)
    local goal, value = tonumber(row.goal), tonumber(row.progress) or 0
    local frac = goal and goal > 0 and math.min(1, value / goal) or 0
    local cx, cy = x + pad + r, y + h / 2
    G.setLineWidth(math.max(1, r * 0.3))
    color(C.faint, 0.8); G.circle("line", cx, cy, r)
    color(accent)
    if frac > 0 then G.arc("line", "open", cx, cy, r, -math.pi / 2, -math.pi / 2 + frac * math.pi * 2, 24) end
    local tx = x + pad * 2 + r * 2
    local right = x + w - pad
    local count = ""
    if goal and goal > 0 then
      count = row.unit == "PCT" and ("%d%%"):format(value) or ("%d / %d"):format(value, goal)
    end
    local cw = count ~= "" and fTiny:getWidth(count) or 0
    if count ~= "" then text(fTiny, count, right - cw, y + pad + (fh(fTitle) - fh(fTiny)) / 2, accent) end
    text(fTitle, Modern.ellipsize(fTitle, row.title or "", right - (cw > 0 and cw + 2 * u or 0) - tx), tx, y + pad, C.text, 0.95)
    if goal and goal > 0 then
      bar(tx, y + pad + fh(fTitle) + 0.8 * u, right - tx, barH, frac, accent)
    else
      text(fTiny, Modern.ellipsize(fTiny, row.description or "", right - tx), tx, y + pad + fh(fTitle) + 0.3 * u, C.muted, 0.95)
    end
  end
  G.pop()
end

-- ------------------ second screen
-- The menu for a second display (ui/second.lua): drawn into a canvas of
-- v.W x v.H pixels and touched rather than pressed, so it's bigger and
-- simpler. Returns the tap targets: { x, y, w, h, action, arg }.
-- v = { W, H, theme, game, gameTitle, totals, chips = { { label, active } },
--       list, scroll, detail, pins, pinMax, flash, Browser, reveal,
--       closeLabel, heading, peers = { { name, open } } }
Modern.SECOND = { header = 92, chips = 50, row = 70, footer = 72 }

function Modern.drawSecond(v)
  G = love.graphics
  Modern.apply(v.theme, "smooth")
  onCanvas, thick = true, true
  -- brighter greys than the menu: the dim ones get lost on a scaled-up panel
  local muted = { (C.muted[1] + C.text[1]) / 2, (C.muted[2] + C.text[2]) / 2, (C.muted[3] + C.text[3]) / 2, 1 }
  local faint = C.muted
  local W, H, L = v.W, v.H, Modern.SECOND
  local hits = {}
  local accent = Modern.accent(v.game)
  local fTitle, fBody, fSmall, fTiny = font(27), font(21), font(18), font(16)
  local pad = 18
  G.push("all")
  G.origin()
  G.clear(C.backdrop[1], C.backdrop[2], C.backdrop[3], 1)

  -- header: game, totals, bar
  text(fTitle, v.heading or "Achievements", pad, 14, C.text)
  if v.gameTitle then textRight(fSmall, v.gameTitle, W - pad, 14 + (fh(fTitle) - fh(fSmall)) / 2, accent) end
  local t = v.totals
  if t then
    local s = ("%d / %d earned · %d / %d pts"):format(t.earned, t.total, t.points, t.maxPoints)
    text(fSmall, s, pad, 14 + fh(fTitle) + 8, muted)
    bar(pad, L.header - 12, W - pad * 2, 5, t.total > 0 and t.earned / t.total or 0, accent)
  end

  -- filter chips
  local cy, cx = L.header + 6, pad
  local chipH = L.chips - 14
  for i, chip in ipairs(v.chips or {}) do
    local cw = fSmall:getWidth(chip.label) + 26
    if cx + cw > W - pad then break end
    if chip.active then rrect("fill", cx, cy, cw, chipH, chipH / 2, accent)
    else
      G.setLineWidth(2); rrect("line", cx + 1, cy + 1, cw - 2, chipH - 2, chipH / 2, faint)
    end
    text(fSmall, chip.label, cx + 13, cy + (chipH - fh(fSmall)) / 2, chip.active and C.backdrop or muted)
    hits[#hits + 1] = { x = cx, y = cy, w = cw, h = chipH, action = "filter", arg = i }
    cx = cx + cw + 8
  end

  local top, bottom = L.header + L.chips, H - L.footer
  local buttons = {}
  if v.detail then
    -- one achievement, big
    local row = v.detail
    local shown = v.Browser.display(row, v.reveal)
    local y = top + 6
    local rr = 22
    icon(pad + rr, y + rr, rr, row)
    local label, scolor = Modern.status(row)
    text(fSmall, label, pad + rr * 2 + 14, y + 2, scolor)
    text(fSmall, ("%d points"):format(row.points or 0), pad + rr * 2 + 14, y + 4 + fh(fSmall), muted)
    y = y + rr * 2 + 14
    local function para(f, str, c, gap)
      for _, line in ipairs(wrap(f, str or "", W - pad * 2)) do
        if y + fh(f) > bottom - 8 then return end
        text(f, line, pad, y, c); y = y + fh(f) + 2
      end
      y = y + (gap or 0)
    end
    para(fTitle, shown.title, C.text, 6)
    para(fBody, shown.description, muted, 12)
    if not row.unlocked and row.goal and row.goal > 0 then
      local count = ("%d / %d"):format(row.progress or 0, row.goal)
      bar(pad, y + fh(fSmall) / 2 - 3, W - pad * 3 - fSmall:getWidth(count), 6, (row.progress or 0) / row.goal, C.progress)
      textRight(fSmall, count, W - pad, y, muted)
      y = y + fh(fSmall) + 14
    end
    if not row.reference then
      para(fSmall, "How it's checked", C.text, 2)
      para(fTiny, Modern.howChecked(row), faint, 8)
      para(fTiny, Modern.origin(row), faint, 0)
    end
    if not (row.reference or row.unlocked or row.archived) then
      buttons[#buttons + 1] = { label = row.pinned and "Unpin" or "Pin", action = "pin", accent = not row.pinned }
    end
    buttons[#buttons + 1] = { label = "Back", action = "back" }
  else
    -- the list
    local rowH = L.row
    G.setScissor(0, top, W, bottom - top)
    if #v.list == 0 then
      local msg = v.totals and "Nothing here yet" or "Load a save to see achievements"
      text(fBody, msg, (W - fBody:getWidth(msg)) / 2, top + 40, faint)
    end
    for n, row in ipairs(v.list) do
      local ry = top + (n - 1) * rowH - (v.scroll or 0)
      if ry + rowH >= top and ry < bottom then
        if row.pinned and not row.unlocked then
          rrect("fill", pad - 8, ry + 3, W - pad * 2 + 16, rowH - 6, 10, C.raised)
          rrect("fill", pad - 8, ry + 12, 4, rowH - 24, 2, accent)
        end
        local r = 15
        icon(pad + r, ry + rowH / 2, r, row)
        local tx = pad + r * 2 + 14
        local shown = v.Browser.display(row, v.reveal)
        local pts = (row.points or 0) > 0 and tostring(row.points) or ""
        local ptsW = pts ~= "" and fSmall:getWidth(pts) + 10 or 0
        text(fBody, Modern.ellipsize(fBody, shown.title, W - pad - tx - ptsW), tx, ry + 10,
             row.unlocked and C.text or muted)
        if pts ~= "" then textRight(fSmall, pts, W - pad, ry + 12, faint) end
        local sy = ry + 14 + fh(fBody)
        local subW = W - pad - tx
        if not row.unlocked and row.goal and (row.progress or 0) > 0 then
          local count = ("%d / %d"):format(row.progress, row.goal)
          local cw = fTiny:getWidth(count)
          bar(tx, sy + fh(fTiny) / 2 - 2, subW - cw - 12, 4, row.progress / row.goal, C.progress)
          textRight(fTiny, count, W - pad, sy, muted)
        else
          local sub
          if row.unlocked and row.at then sub = "Earned " .. (dateOf(row.at) or "")
          elseif row.pinned then sub = "Pinned · " .. tostring(shown.description or "")
          elseif row.raType == "missable" then sub = "Missable · " .. tostring(shown.description or "")
          else sub = shown.description end
          text(fTiny, Modern.ellipsize(fTiny, sub or "", subW), tx, sy, faint)
        end
        local hy, hh = math.max(ry, top), math.min(ry + rowH, bottom) - math.max(ry, top)
        if hh > 8 then hits[#hits + 1] = { x = 0, y = hy, w = W, h = hh, action = "open", arg = n } end
      end
    end
    G.setScissor()
    if #v.list * rowH > bottom - top then
      local trackH = bottom - top
      local thumbH = math.max(30, trackH * trackH / (#v.list * rowH))
      local maxScroll = #v.list * rowH - trackH
      local thumbY = top + (trackH - thumbH) * ((v.scroll or 0) / math.max(1, maxScroll))
      rrect("fill", W - 6, thumbY, 3, thumbH, 1.5, faint, 0.7)
    end
    -- the other mods sharing the screen (ui/screenshare.lua), to switch to
    for i, peer in ipairs(v.peers or {}) do
      buttons[#buttons + 1] = { label = peer.name, action = "peer", arg = i }
    end
    buttons[#buttons + 1] = { label = ("Pinned %d/%d"):format(v.pins or 0, v.pinMax or 3), action = "pinned",
                              accent = v.pinnedOnly }
  end
  buttons[#buttons + 1] = { label = v.closeLabel or "Close", action = "close" }

  -- footer buttons, right to left from the edge
  local fy = H - L.footer + 12
  local bh = L.footer - 24
  rrect("fill", 0, H - L.footer, W, L.footer, 0, C.panel)
  local bx = W - pad
  for i = #buttons, 1, -1 do
    local b = buttons[i]
    local bw = math.max(96, fBody:getWidth(b.label) + 34)
    bx = bx - bw
    if b.accent then rrect("fill", bx, fy, bw, bh, 12, accent)
    else rrect("fill", bx, fy, bw, bh, 12, C.raised) end
    text(fBody, b.label, bx + (bw - fBody:getWidth(b.label)) / 2, fy + (bh - fh(fBody)) / 2,
         b.accent and C.backdrop or C.text)
    hits[#hits + 1] = { x = bx, y = fy, w = bw, h = bh, action = b.action, arg = b.arg }
    bx = bx - 10
  end
  if v.flash then text(fSmall, v.flash, pad, fy + (bh - fh(fSmall)) / 2, accent) end

  G.pop()
  onCanvas, thick = false, false
  return hits
end

-- after Modern.drawSecond, even if it failed partway, so the main menu
-- doesn't come out thick or think it's on the canvas
function Modern.endSecond()
  onCanvas, thick = false, false
end

local SignIn_LABELS = { space = "Space", delete = "Del", done = "Sign in" }

-- ------------------ sign-in screen (ui/signin.lua holds its state)
-- deps: { mod, game, form = SignIn.new(...) }. Drawn at window size from
-- render.hud like the menu, and it records where each key landed so a tap
-- can find it (form.hits).
function Modern.newSignIn(deps)
  local mod, game, form = deps.mod, deps.game, deps.form
  local self = { isMenu = true, isOpaque = true, game = game, modern = true, signIn = form }
  form.hits = {}

  function self:update()
    local input = game.input
    if form.finished then game.stack:pop() return end
    if not input then return end
    -- skip the frame we opened on, so the START press doesn't sign in
    if not self.settled then self.settled = true return end
    for _, b in ipairs({ "up", "down", "left", "right", "a", "b", "select", "start" }) do
      if input:wasPressed(b) then form:button(b) end
    end
  end

  function self:drawsWidescreen() return true end
  function self:drawWidescreen(w, h)
    Modern.apply(mod.options:get("menuTheme"))
    love.graphics.setColor(C.backdrop)
    love.graphics.rectangle("fill", 0, 0, w or 4000, h or 4000)
    love.graphics.setColor(1, 1, 1, 1)
  end
  function self:draw()
    Modern.apply(mod.options:get("menuTheme"))
    love.graphics.setColor(C.backdrop)
    love.graphics.rectangle("fill", 0, 0, 1000, 1000)
    love.graphics.setColor(1, 1, 1, 1)
  end

  function self:drawWindow(vp)
    G = love.graphics
    local x0, y0, W, H = Modern.region(vp, mod.options:get("menuSize"))
    local u = Modern.unit(vp, W, H)
    if H > W * 1.2 then H = H - Modern.deckHeight(vp.width or W, vp.height or H) end
    Modern.apply(mod.options:get("menuTheme"), mod.options:get("menuFont"), u)
    local accent = Modern.accent(deps.engine and deps.engine.game)
    local fTitle, fBody, fSmall, fTiny = font(8 * u), font(5.4 * u), font(4.6 * u), font(4 * u)
    local p = 6 * u
    local hits = {}
    G.push("all")
    G.setScissor(x0, y0, W, H)
    rrect("fill", x0, y0, W, H, 0, C.backdrop)
    rrect("fill", x0, y0, W, 1.2 * u, 0, accent)

    local y = y0 + p * 0.9
    text(fTitle, form.title, x0 + p, y, C.text)
    y = y + fh(fTitle) + 2 * u
    if form.note then
      text(fTiny, Modern.ellipsize(fTiny, form.note, W - 2 * p), x0 + p, y, C.muted)
      y = y + fh(fTiny) + 3 * u
    end

    -- the two fields
    local fieldH = fh(fBody) + 5 * u
    local labelW = math.max(fSmall:getWidth("Username"), fSmall:getWidth("Password")) + 4 * u
    for i, f in ipairs({ { "Username", form.user }, { "Password", ("\226\128\162"):rep(#form.pass) } }) do
      local active = form.field == i
      local fx, fw = x0 + p + labelW, W - 2 * p - labelW
      text(fSmall, f[1], x0 + p, y + (fieldH - fh(fSmall)) / 2, active and C.text or C.muted)
      rrect("fill", fx, y, fw, fieldH, 2.5 * u, C.raised)
      if active then
        G.setLineWidth(math.max(1, 0.5 * u))
        rrect("line", fx, y, fw, fieldH, 2.5 * u, accent)
      end
      local shown = f[2]
      -- keep the end of a long value in view, with a caret after it
      while shown ~= "" and fBody:getWidth(shown .. "_") > fw - 6 * u do shown = shown:sub(2) end
      text(fBody, shown .. (active and "_" or ""), fx + 3 * u, y + (fieldH - fh(fBody)) / 2, C.text)
      hits[#hits + 1] = { x = x0 + p, y = y, w = W - 2 * p, h = fieldH, field = i }
      y = y + fieldH + 2.5 * u
    end
    if form.message then
      text(fTiny, form.message, x0 + p, y, accent)
    end
    y = y + fh(fTiny) + 2 * u

    -- the keyboard, ten keys wide; the action row is wider keys
    local rows = form:rows()
    local footH = fh(fTiny) + 3 * u
    local gap = 1.6 * u
    local kbH = (y0 + H - p - footH) - y
    local keyH = math.max(fh(fBody) + 2 * u, (kbH - gap * (#rows - 1)) / #rows)
    local kbW = W - 2 * p
    for r, row in ipairs(rows) do
      local isAction = r == #rows
      -- the action row: page and space take more room
      local weights = isAction and { 1, 2, 1, 1.6 } or nil
      local total = 0
      for c = 1, #row do total = total + (weights and weights[c] or 1) end
      local unitW = (kbW - gap * (isAction and (#row - 1) or 9)) / (isAction and total or 10)
      local kx = x0 + p
      if not isAction and #row < 10 then kx = kx + (10 - #row) * (unitW + gap) / 2 end
      for c, key in ipairs(row) do
        local kw = unitW * (weights and weights[c] or 1)
        local here = form.row == r and form.col == c
        rrect("fill", kx, y, kw, keyH, 2 * u, here and accent or C.raised)
        local label = isAction and (key == "page" and form:pageLabel() or SignIn_LABELS[key]) or key
        local f = isAction and fSmall or fBody
        text(f, label, kx + (kw - f:getWidth(label)) / 2, y + (keyH - fh(f)) / 2,
             here and C.backdrop or C.text)
        hits[#hits + 1] = { x = kx, y = y, w = kw, h = keyH, row = r, col = c }
        kx = kx + kw + gap
      end
      y = y + keyH + gap
    end

    local hint = form.keyboard and "Typing on the keyboard  Tab next field  Enter sign in"
      or "A type  B delete  SELECT next field  START sign in"
    text(fTiny, Modern.ellipsize(fTiny, hint, W - 2 * p), x0 + p, y0 + H - p - fh(fTiny), C.muted)
    G.pop()
    form.hits = hits
  end
  return self
end

-- ------------------ screen
-- deps: { mod, engine, Browser, Share, game }
function Modern.newScreen(deps)
  local mod, engine, Browser, Share, game = deps.mod, deps.engine, deps.Browser, deps.Share, deps.game
  local self = { isMenu = true, isOpaque = true, game = game, modern = true }

  local filters = Browser.filtersFor(mod, engine)
  local reveal = mod.options:get("showHidden") == true
  local st = { filter = 1, index = 1, scroll = 0, rows = {}, list = {}, page = 1, modal = nil,
               held = nil, heldFor = 0, repeatAt = 0, visible = 6 }
  self.state = st

  local function rebuild()
    st.rows = Browser.model(engine, { reference = mod.options:get("showReference") })
    st.list = Browser.filtered(st.rows, filters[st.filter].id)
    st.index = math.max(1, math.min(st.index, #st.list))
  end
  rebuild()

  local function move(delta)
    if #st.list == 0 then return end
    local before = st.index
    st.index = math.max(1, math.min(#st.list, st.index + delta))
    if st.index ~= before then st.page = 1 end
  end

  local function setFilter(delta)
    st.filter = (st.filter - 1 + delta) % #filters + 1
    st.index, st.scroll, st.page = 1, 0, 1
    rebuild()
  end

  function self:update(dt)
    dt = tonumber(dt) or 1 / 60
    if st.flashFor then
      st.flashFor = st.flashFor - dt
      if st.flashFor <= 0 then st.flash, st.flashFor = nil, nil end
    end
    local input = game.input
    if not input then return end
    -- Close a frame after B or START, and skip the frame we opened on, so
    -- neither press reaches the screen underneath (the Mods manager, when
    -- opened from OPEN TROPHIES).
    if st.closing then game.stack:pop() return end
    if not st.settled then st.settled = true return end
    local function pressed(b) return input:wasPressed(b) end
    if st.modal then
      -- pages: 1 leaderboard card, 2 extra credit, 3 about
      if st.modal == 1 and pressed("a") and Share and Share.pressNote() then return end
      if pressed("b") or pressed("a") or pressed("select") or pressed("start") then st.modal = nil
      elseif pressed("right") and Share then st.modal = math.min(3, st.modal + 1)
      elseif pressed("left") and Share then st.modal = math.max(1, st.modal - 1) end
      return
    end
    if pressed("b") then st.closing = true return end
    if pressed("start") then
      local row = st.list[st.index]
      local msg = Browser.togglePin(engine, row)
      if msg then
        st.flash, st.flashFor = msg:sub(1, 1) .. msg:sub(2):lower(), 1.5
        local key = row.key
        rebuild()
        for i, r in ipairs(st.list) do if r.key == key then st.index = i end end
      end
      return
    end
    if pressed("select") then
      st.modal = Share and 1 or 3
      if st.modal == 1 then pcall(engine.dispatch, engine, "ui.card_opened", {}) end
      return
    end
    if pressed("a") and st.list[st.index] and not st.list[st.index].reference then
      st.page = st.page == 1 and 2 or 1
    end
    if pressed("left") then setFilter(-1) end
    if pressed("right") then setFilter(1) end
    if pressed("up") then move(-1); st.held, st.heldFor = "up", 0 end
    if pressed("down") then move(1); st.held, st.heldFor = "down", 0 end
    -- hold UP or DOWN to keep scrolling
    if st.held and input.isDown and input:isDown(st.held) then
      st.heldFor = st.heldFor + dt
      if st.heldFor >= REPEAT_DELAY then
        st.repeatAt = st.repeatAt + dt
        while st.repeatAt >= REPEAT_RATE do
          st.repeatAt = st.repeatAt - REPEAT_RATE
          move(st.held == "up" and -1 or 1)
        end
      end
    else
      st.held, st.heldFor, st.repeatAt = nil, 0, 0
    end
  end

  -- Gen 2 paints the window white behind an opaque screen unless the
  -- screen draws the whole window itself, so this fills it with the backdrop.
  function self:drawsWidescreen() return true end
  function self:drawWidescreen(w, h)
    Modern.apply(mod.options:get("menuTheme"))
    love.graphics.setColor(C.backdrop)
    love.graphics.rectangle("fill", 0, 0, w or 4000, h or 4000)
    love.graphics.setColor(1, 1, 1, 1)
  end

  -- The game frame under the menu gets the backdrop too, so nothing shows
  -- through if the window draw is a frame late.
  function self:draw()
    Modern.apply(mod.options:get("menuTheme"))
    love.graphics.setColor(C.backdrop)
    love.graphics.rectangle("fill", 0, 0, 1000, 1000)
    love.graphics.setColor(1, 1, 1, 1)
  end

  -- ------------------ window drawing, called from the render.hud hook
  function self:drawWindow(vp)
    G = love.graphics
    local size = mod.options:get("menuSize")
    local x0, y0, W, H = Modern.region(vp, size)
    local u = Modern.unit(vp, W, H)
    local portrait = size ~= "game" and H > W * 1.2
    local p = 6 * u
    Modern.apply(mod.options:get("menuTheme"), mod.options:get("menuFont"), u)
    local accent = Modern.accent(engine.game)
    local fTitle, fBody, fSmall, fTiny = font(8 * u), font(5.4 * u), font(4.6 * u), font(4 * u)
    local hair = math.max(1, 0.35 * u)

    G.push("all")
    G.setScissor(x0, y0, W, H)
    rrect("fill", x0, y0, W, H, 0, C.backdrop)
    -- On an upright phone the touch pad sits along the bottom, so the
    -- content stops above it. The backdrop still fills the screen.
    if portrait then H = H - Modern.deckHeight(vp.width or W, vp.height or H) end
    -- thin accent line along the top edge
    rrect("fill", x0, y0, W, 1.2 * u, 0, accent)

    -- ------------------ header
    local t = engine:totals()
    local hx, hy = x0 + p, y0 + p * 0.9
    text(fTitle, "Achievements", hx, hy, C.text)
    local cartList = engine.activeList and engine:activeList() or nil
    local gameName = cartList and cartList.title
      or Modern.GAME_NAMES[engine.game or ""] or (engine.game and engine.game:upper()) or "No save loaded"
    local nameW = fSmall:getWidth(gameName)
    local dotR = 1.6 * u
    textRight(fSmall, gameName, x0 + W - p, hy + (fh(fTitle) - fh(fSmall)) / 2, C.muted)
    color(accent); G.circle("fill", x0 + W - p - nameW - dotR * 2.4, hy + fh(fTitle) / 2, dotR)

    local by = hy + fh(fTitle) + 2.5 * u
    local stats = ("%d / %d earned  ·  %d / %d pts"):format(t.earned, t.total, t.points, t.maxPoints)
    local statsW = fTiny:getWidth(stats)
    local barW = W - 2 * p - statsW - 5 * u
    bar(hx, by + fh(fTiny) / 2 - 1.2 * u, barW, 2.4 * u, t.total > 0 and t.earned / t.total or 0, accent)
    textRight(fTiny, stats, x0 + W - p, by, C.muted)

    -- filter chips, scrolled so the current one stays on screen
    local cy = by + fh(fTiny) + 3 * u
    local chipH = fh(fSmall) + 2.4 * u
    local chips, total = {}, 0
    for i, f in ipairs(filters) do
      local label = f.title or Modern.FILTER_LABELS[f.id] or f.label
      local w = fSmall:getWidth(label) + 6 * u
      chips[i] = { label = label, w = w, x = total }
      total = total + w + 2.5 * u
    end
    local avail = W - 2 * p
    local cur = chips[st.filter]
    local shift = 0
    if total > avail then
      shift = math.max(0, math.min(total - avail, cur.x + cur.w / 2 - avail / 2))
    end
    G.setScissor(x0 + p, y0, avail, H)
    G.setLineWidth(hair)
    for i, c in ipairs(chips) do
      local cx = hx + c.x - shift
      if i == st.filter then
        rrect("fill", cx, cy, c.w, chipH, chipH / 2, accent)
        text(fSmall, c.label, cx + 3 * u, cy + 1.2 * u, C.onAccent)
      else
        rrect("line", cx, cy, c.w, chipH, chipH / 2, C.border)
        text(fSmall, c.label, cx + 3 * u, cy + 1.2 * u, C.muted)
      end
    end
    G.setScissor(x0, y0, W, H)

    -- ------------------ body
    local footH = fh(fTiny) + 4 * u
    local top = cy + chipH + 3.5 * u
    local bottom = y0 + H - footH
    -- Landscape puts the details beside the list, portrait puts them below.
    local listW, px, py, pw, ph
    if portrait then
      listW = W - 2 * p
      local split = top + math.floor((bottom - top) * 0.58)
      px, py, pw, ph = hx, split + 2 * u, listW, bottom - split - 2 * u
      bottom = split
    else
      listW = math.floor((W - 3 * p) * 0.54)
      px, py = hx + listW + p, top
      pw, ph = x0 + W - p - px, bottom - top
    end
    local lx = hx
    local rowH = fh(fBody) + fh(fTiny) + 3.6 * u
    st.visible = math.max(1, math.floor((bottom - top) / rowH))
    if st.index - st.scroll > st.visible then st.scroll = st.index - st.visible end
    if st.index - st.scroll < 1 then st.scroll = math.max(0, st.index - 1) end

    if #st.list == 0 then
      local msg = engine.active and "Nothing here yet" or "Load a save to see achievements"
      text(fBody, msg, lx + (listW - fBody:getWidth(msg)) / 2, top + (bottom - top) / 2 - fh(fBody), C.faint)
    end
    -- only whole rows are drawn, since a part row would run under the footer

    G.setScissor(lx - 1, top, listW + 2, bottom - top)
    for i = 1, st.visible do
      local n = st.scroll + i
      local row = st.list[n]
      if not row then break end
      local ry = top + (i - 1) * rowH
      if n == st.index then
        rrect("fill", lx, ry, listW, rowH - 1.2 * u, 2.5 * u, C.raised)
        rrect("fill", lx, ry + 2 * u, 1.2 * u, rowH - 5.2 * u, 0.6 * u, accent)
      end
      local r = 3.6 * u
      icon(lx + 4 * u + r, ry + (rowH - 1.2 * u) / 2, r, row)
      if row.pinned and not row.unlocked then
        -- a pin: an accent dot on the icon's shoulder
        color(C.panel); G.circle("fill", lx + 4 * u + 2 * r - 0.4 * u, ry + (rowH - 1.2 * u) / 2 - r + 0.4 * u, 1.7 * u)
        color(accent); G.circle("fill", lx + 4 * u + 2 * r - 0.4 * u, ry + (rowH - 1.2 * u) / 2 - r + 0.4 * u, 1.2 * u)
      end
      local tx = lx + 6 * u + 2 * r
      local shown = Browser.display(row, reveal)
      local pts = (row.points or 0) > 0 and tostring(row.points) or ""
      local ptsW = pts ~= "" and fTiny:getWidth(pts) + 2 * u or 0
      local titleColor = (row.unlocked or n == st.index) and C.text or C.muted
      text(fBody, Modern.ellipsize(fBody, shown.title, listW - (tx - lx) - ptsW - 3 * u), tx, ry + 1.2 * u, titleColor)
      if pts ~= "" then textRight(fTiny, pts, lx + listW - 3 * u, ry + 1.2 * u + (fh(fBody) - fh(fTiny)) / 2, C.faint) end
      local sy = ry + 1.2 * u + fh(fBody) + 0.4 * u
      local subW = listW - (tx - lx) - 3 * u
      if not row.unlocked and row.goal and (row.progress or 0) > 0 then
        local label = ("%d / %d"):format(row.progress, row.goal)
        local lw = fTiny:getWidth(label)
        bar(tx, sy + fh(fTiny) / 2 - 0.8 * u, subW - lw - 3 * u, 1.6 * u, row.progress / row.goal, C.progress)
        textRight(fTiny, label, tx + subW, sy, C.muted)
      else
        local sub
        if row.unlocked and row.at then sub = "Earned " .. (dateOf(row.at) or "")
        elseif row.archived then sub = "Archived · mod not loaded"
        elseif row.pinned then sub = "Pinned · " .. tostring(shown.description or "")
        elseif row.raType == "missable" then sub = "Missable · " .. tostring(shown.description or "")
        else sub = shown.description end
        text(fTiny, Modern.ellipsize(fTiny, sub, subW), tx, sy, C.faint)
      end
    end
    G.setScissor(x0, y0, W, H)
    -- scrollbar
    if #st.list > st.visible then
      local trackH = bottom - top
      local thumbH = math.max(6 * u, trackH * st.visible / #st.list)
      local thumbY = top + (trackH - thumbH) * (st.scroll / math.max(1, #st.list - st.visible))
      rrect("fill", lx + listW + 0.8 * u, thumbY, 1 * u, thumbH, 0.5 * u, C.faint, 0.7)
    end

    -- ------------------ side panel
    rrect("fill", px, py, pw, ph - 1.2 * u, 3 * u, C.panel)
    local row = st.list[st.index]
    if row then
      local ip = 5 * u
      local ix, iy, iw = px + ip, py + ip, pw - 2 * ip
      local shown = Browser.display(row, reveal)
      local bigR = 6 * u
      icon(ix + bigR, iy + bigR, bigR, row)
      local label, scolor = Modern.status(row)
      local lx2 = ix + bigR * 2 + 4 * u
      text(fSmall, Modern.ellipsize(fSmall, label, ix + iw - lx2), lx2, iy + bigR - fh(fSmall) / 2, scolor)
      local y = iy + bigR * 2 + 4 * u
      local limit = py + ph - 1.2 * u - ip - fh(fTiny) - 2 * u
      local function para(f, s, c, gap)
        for _, line in ipairs(wrap(f, s, iw)) do
          if y + fh(f) > limit then return end
          text(f, line, ix, y, c); y = y + fh(f)
        end
        y = y + (gap or 2.5 * u)
      end
      if st.page == 1 then
        para(fBody, shown.title, C.text, 1 * u)
        if (row.points or 0) > 0 then para(fSmall, row.points .. (row.points == 1 and " point" or " points"), accent, 3 * u) end
        para(fSmall, shown.description, C.muted, 3.5 * u)
        if row.category == "CHALLENGE" then
          -- RA's text says Set Mode, so spell out what that means here
          para(fTiny, "Challenge: needs OPTION > BATTLE STYLE set to SET. A shows the full rules.", accent, 3 * u)
        end
        if not row.unlocked and row.goal then
          local labelP = ("%d / %d %s"):format(row.progress or 0, row.goal, (row.unit or ""):lower())
          if y + fh(fTiny) * 2 < limit then
            bar(ix, y, iw, 2 * u, (row.progress or 0) / row.goal, C.progress)
            y = y + 3.5 * u
            text(fTiny, labelP, ix, y, C.muted); y = y + fh(fTiny) + 3 * u
          end
        end
        para(fTiny, Modern.origin(row), C.faint, 1 * u)
        if row.unlocked and row.at then para(fTiny, "Earned " .. (dateOf(row.at) or ""), C.faint, 1 * u) end
      else
        para(fBody, "How it's checked", C.text, 2.5 * u)
        para(fSmall, Modern.howChecked(row), C.muted, 3.5 * u)
        if row.official and row.raId then
          para(fTiny, ("RetroAchievements game %s, achievement %s"):format(tostring(row.raGameId or "?"), tostring(row.raId)), C.faint, 1 * u)
        end
        para(fTiny, "Unlocked locally. Nothing is sent to RetroAchievements.", C.faint, 1 * u)
      end
      if not row.reference then
        local hintY = py + ph - 1.2 * u - ip - fh(fTiny)
        local capH = fh(fTiny) + 1.2 * u
        local w = keycap(ix, hintY - 0.6 * u, capH, "A", fTiny)
        text(fTiny, st.page == 1 and "How it's checked" or "Back to details", ix + w + 2 * u, hintY, C.faint)
      end
    end

    -- ------------------ footer
    local fy = y0 + H - footH + 1.2 * u
    local capH = fh(fTiny) + 1.2 * u
    local fx = hx
    local function hint(cap, label)
      local w = keycap(fx, fy, capH, cap, fTiny)
      text(fTiny, label, fx + w + 1.6 * u, fy + 0.6 * u, C.faint)
      fx = fx + w + 1.6 * u + fTiny:getWidth(label) + 4.5 * u
    end
    hint("leftright", "Filter")
    hint("updown", "Move")
    local sel = st.list[st.index]
    if sel and not (sel.reference or sel.unlocked or sel.archived) then
      hint("START", sel.pinned and "Unpin" or "Pin")
    end
    if Share then hint("SELECT", "Leaderboard") end
    hint("B", "Back")
    if st.flash then
      local fw = fTiny:getWidth(st.flash)
      text(fTiny, st.flash, x0 + W - fw - 6 * u, fy + 0.6 * u, accent)
    end

    if st.modal then self:drawModal(x0, y0, W, H, u, accent, fonts) end
    G.pop()
  end

  -- SELECT pages: leaderboard card (1), extra credit (2), credits (3).
  function self:drawModal(x0, y0, W, H, u, accent)
    local fBody, fSmall, fTiny = font(5.6 * u), font(4.6 * u), font(4 * u)
    rrect("fill", x0, y0, W, H, 0, C.backdrop, 0.78)
    local mw, mh = W * 0.84, H * 0.80
    local mx, my = x0 + (W - mw) / 2, y0 + (H - mh) / 2
    rrect("fill", mx, my, mw, mh, 4 * u, C.panel)
    rrect("fill", mx, my, mw, 1.2 * u, 0, accent)
    local ip = 6 * u
    local x, y = mx + ip, my + ip
    -- tabs
    local tabs = Share and { "Leaderboard card", "Extra credit", "About" } or { "About" }
    local tx = x
    for i, label in ipairs(tabs) do
      local active = (Share and i or 3) == st.modal
      text(fSmall, label, tx, y, active and C.text or C.faint)
      if active then rrect("fill", tx, y + fh(fSmall) + 0.8 * u, fSmall:getWidth(label), 0.8 * u, 0.4 * u, accent) end
      tx = tx + fSmall:getWidth(label) + 6 * u
    end
    y = y + fh(fSmall) + 5 * u
    local iw = mw - 2 * ip
    if st.modal == 1 and Share then
      local ok, card = pcall(Share.card, engine)
      if not ok or not card then
        text(fBody, "Load a save first.", x, y, C.muted)
      else
        local clock = card.time and ("%d:%02d"):format(math.floor(card.time / 60), card.time % 60) or "–"
        local fields = {
          { "Game", card.title or Modern.SHORT_NAMES[card.game] or card.game }, { "Trainer", tostring(card.name) },
          { "Points", ("%d / %d"):format(card.points, card.maxPoints) },
          { "Earned", ("%d / %d"):format(card.earned, card.total) },
          { "Time", clock }, { "Save ID", card.saveId }, { "Check code", card.code },
        }
        local labelW = fSmall:getWidth("Check code") + 6 * u
        for _, f in ipairs(fields) do
          text(fSmall, f[1], x, y + (fh(fBody) - fh(fSmall)) / 2, C.faint)
          text(fBody, f[2], x + labelW, y, f[1] == "Check code" and accent or C.text)
          y = y + fh(fBody) + 1.4 * u
        end
        y = y + 2.5 * u
        local stop = my + mh - ip - fh(fTiny) * 2 - 3 * u
        local notes = Share.noteLines(card)
        local hint = #notes > 0 and table.concat(notes, " ")
          or ("Only achievements from the RetroAchievements list count. Enter these at " ..
              (deps.boardUrl or "") .. " or with /score on Discord.")
        for _, line in ipairs(wrap(fTiny, hint, iw)) do
          if y + fh(fTiny) > stop then break end
          text(fTiny, line, x, y, C.muted); y = y + fh(fTiny)
        end
      end
    elseif st.modal == 2 and Share then
      local ok, card = pcall(Share.extraCard, engine)
      if not ok or not card then
        text(fBody, "Load a save first.", x, y, C.muted)
      else
        local labelW = fSmall:getWidth("Extra code") + 6 * u
        local function field(label, value, col)
          text(fSmall, label, x, y + (fh(fBody) - fh(fSmall)) / 2, C.faint)
          text(fBody, value, x + labelW, y, col or C.text)
          y = y + fh(fBody) + 1.4 * u
        end
        field("Trainer", tostring(card.name))
        field("Save ID", card.saveId)
        y = y + 1.5 * u
        local stop = my + mh - ip - fh(fTiny) * 5 - 3 * u
        if #card.sources == 0 then
          text(fSmall, "No bonus or mod achievements here yet.", x, y, C.muted)
          y = y + fh(fSmall) + 1.4 * u
        end
        for i, src in ipairs(card.sources) do
          if y + fh(fBody) > stop then
            text(fTiny, ("…and %d more"):format(#card.sources - i + 1), x, y, C.muted)
            y = y + fh(fTiny) + 1 * u
            break
          end
          text(fBody, Share.extraLine(src), x, y, C.text)
          if src.label and src.label:lower() ~= src.id then
            textRight(fTiny, src.label, x + iw, y + (fh(fBody) - fh(fTiny)) / 2, C.faint)
          end
          y = y + fh(fBody) + 0.8 * u
        end
        y = y + 1.5 * u
        field("Extra code", card.code, accent)
        for _, line in ipairs(wrap(fTiny, ("%d point%s from %d achievement%s. For the Extra Credit board (bonus and mod achievements): enter each line above with /extra on Discord, or the Extra Credit form at %s."):format(card.points, card.points == 1 and "" or "s", card.earned, card.earned == 1 and "" or "s", deps.boardUrl or ""), iw)) do
          if y + fh(fTiny) > my + mh - ip - fh(fTiny) * 2 - 3 * u then break end
          text(fTiny, line, x, y, C.muted); y = y + fh(fTiny)
        end
      end
    else
      for _, s in ipairs({
        "Recomp Achievements is an unofficial fan project inspired by RetroAchievements.",
        "Achievement lists, titles and descriptions are by RetroAchievements and their authors. Unlocks are checked by this mod and saved in your game; nothing is sent to RetroAchievements.",
        "Not affiliated with, endorsed by or supported by RetroAchievements.",
      }) do
        for _, line in ipairs(wrap(fSmall, s, iw)) do
          if y + fh(fSmall) > my + mh - ip - fh(fTiny) * 2 - 3 * u then break end
          text(fSmall, line, x, y, C.muted); y = y + fh(fSmall)
        end
        y = y + 3 * u
      end
    end
    -- button hints along the bottom edge
    local capH = fh(fTiny) + 1.2 * u
    local hy = my + mh - ip - capH
    local function capWidth(label) return math.max(capH, fTiny:getWidth(label) + capH * 0.6) end
    local closeX = mx + mw - ip - fTiny:getWidth("Close") - 1.6 * u - capWidth("B")
    local w = keycap(closeX, hy, capH, "B", fTiny)
    text(fTiny, "Close", closeX + w + 1.6 * u, hy + 0.6 * u, C.faint)
    if Share then
      local cw = keycap(mx + ip, hy, capH, "leftright", fTiny)
      text(fTiny, "Switch", mx + ip + cw + 1.6 * u, hy + 0.6 * u, C.faint)
    end
  end

  return self
end

return Modern

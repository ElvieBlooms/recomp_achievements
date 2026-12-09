-- ui/toast.lua
-- Unlock popups and progress notes. One popup at a time from a small
-- queue: it slides in, holds, and slides out. They draw on render.hud
-- after the frame is composed, so they sit over gameplay without being a
-- stack state, and never take input or pause the game.
--
-- A popup is never the proof of an unlock. The engine writes the ledger
-- first and only then calls push(), so turning popups off changes nothing
-- about what is saved.
-- ------------------

local Toast = {}
Toast.__index = Toast

Toast.HOLD = 2.6      -- seconds fully shown
Toast.SLIDE = 0.18    -- seconds to slide in or out
Toast.MAX_QUEUE = 12  -- past this, extra unlocks fold into one "+N more" popup
-- Progress notes ("3 / 50") get their own lighter lane at the top left.
Toast.PROGRESS_HOLD = 1.8
Toast.PROGRESS_QUEUE = 6
Toast.PROGRESS_SLOTS = 3  -- cards shown at once, stacked

local function now()
  local timer = love and love.timer
  if timer and timer.getTime then return timer.getTime() end
  return os.clock()
end

-- chime (ui/chime.lua) is optional. It plays as each popup appears, or
-- straight away when popups are off.
function Toast.new(mod, util, Text, chime)
  return setmetatable({ mod = mod, util = util, Text = Text, chime = chime, queue = {},
                        current = nil, overflow = 0, pqueue = {}, pactive = {} }, Toast)
end

function Toast:sound(kind)
  if self.chime then pcall(self.chime.play, self.chime, kind) end
end

function Toast:enabled()
  return self.mod.options:get("toasts") ~= false
end

-- def is the registry definition; shown is what to display for it on this
-- game (Registry:display, the official RA text when linked).
function Toast:push(def, shown)
  if not self:enabled() then return self:sound("unlock") end
  if #self.queue >= Toast.MAX_QUEUE then
    self.overflow = self.overflow + 1
    return
  end
  shown = shown or def
  local points = shown.points or def.points or 0
  self.queue[#self.queue + 1] = {
    kind = "unlock", title = shown.title or def.title, points = points,
    badge = shown.badge,
    heading = "ACHIEVEMENT!",
    line = shown.title or def.title,
    right = points > 0 and (tostring(points) .. "P") or "",
  }
end

function Toast:pushSummary(n)
  if not self:enabled() then return self:sound("summary") end
  self.queue[#self.queue + 1] = {
    kind = "summary", title = ("%d past milestones"):format(n),
    heading = "WELCOME BACK!",
    line = ("%d PAST MILESTONES"):format(n),
    right = "", from = "",
  }
end

function Toast:progressEnabled()
  return self.mod.options:get("progressPopups") ~= false
end

-- An achievement moved along (never the backfill on load).
-- A newer value for a card already waiting or showing updates that card.
-- Goals that count the same thing (Pokédex 10/50/100 all at 12) show only
-- the nearest one: same unit and count, smallest goal wins.
-- Up to three cards show at once, stacked down from the top left.
local function sameThing(a, b)
  return a.unit ~= nil and a.unit == b.unit and a.value == b.value
end

function Toast:pushProgress(def, shown, value, goal)
  if not self:progressEnabled() then return end
  shown = shown or def
  local note = { key = def.key, title = shown.title or def.title, value = value, goal = goal,
                 unit = def.unit }
  local t = now()
  local function adopt(into)
    into.key, into.title, into.value, into.goal = note.key, note.title, note.value, note.goal
  end
  for _, list in ipairs({ self.pactive, self.pqueue }) do
    for _, c in ipairs(list) do
      if c.key == note.key then
        c.value, c.goal = value, goal
        if c.started then c.started = math.max(c.started, t - Toast.SLIDE) end -- stay up a bit longer
        return
      end
    end
  end
  for _, list in ipairs({ self.pactive, self.pqueue }) do
    for _, c in ipairs(list) do
      if sameThing(c, note) then
        if note.goal < c.goal then adopt(c) end
        return
      end
    end
  end
  if #self.pqueue >= Toast.PROGRESS_QUEUE then table.remove(self.pqueue, 1) end
  self.pqueue[#self.pqueue + 1] = note
end

-- Moves the progress cards along and returns { { note, shown }, ... } top
-- to bottom. New cards wait while an unlock popup shows, so the two never
-- overlap.
function Toast:tickProgress()
  local t = now()
  local total = Toast.SLIDE * 2 + Toast.PROGRESS_HOLD
  for i = #self.pactive, 1, -1 do
    if t - self.pactive[i].started >= total then table.remove(self.pactive, i) end
  end
  if not (self.current or #self.queue > 0) then
    while #self.pactive < Toast.PROGRESS_SLOTS and #self.pqueue > 0 do
      local c = table.remove(self.pqueue, 1)
      c.started = t
      self.pactive[#self.pactive + 1] = c
    end
  end
  local out = {}
  for _, c in ipairs(self.pactive) do
    local age = t - c.started
    local shown
    if age < Toast.SLIDE then shown = age / Toast.SLIDE
    elseif age > total - Toast.SLIDE then shown = (total - age) / Toast.SLIDE
    else shown = 1 end
    out[#out + 1] = { c, shown }
  end
  return out
end

function Toast:clear()
  self.queue, self.current, self.overflow = {}, nil, 0
  self.pqueue, self.pactive = {}, {}
end

-- Moves the queue along; returns the popup to draw and how far it has slid in (0..1).
function Toast:tick()
  local t = now()
  if not self.current then
    if #self.queue == 0 and self.overflow > 0 then
      self.queue[1] = { kind = "more", title = ("+%d more"):format(self.overflow),
                        heading = "ACHIEVEMENTS!", line = ("+%d MORE"):format(self.overflow),
                        right = "", from = "" }
      self.overflow = 0
    end
    local nextOne = table.remove(self.queue, 1)
    if not nextOne then return nil end
    nextOne.started = t
    self.current = nextOne
    self:sound(nextOne.kind or "unlock")
  end
  local c = self.current
  local age = t - c.started
  local total = Toast.SLIDE * 2 + Toast.HOLD
  if age >= total then
    self.current = nil
    return self:tick()
  end
  local shown
  if age < Toast.SLIDE then shown = age / Toast.SLIDE
  elseif age > total - Toast.SLIDE then shown = (total - age) / Toast.SLIDE
  else shown = 1 end
  return c, shown
end

-- POPUP STYLE: "modern" (a banner in the menu's palette), "corner" (a
-- small card at the top right) or "classic" (the Game Boy text box).
function Toast:style()
  local s = self.mod.options:get("popupStyle")
  if not self.Modern then return "classic" end
  if s == "classic" then
    -- the Game Boy box needs Gen 1's tile font
    return self.mod.generation == 1 and "classic" or "modern"
  end
  if s == "corner" then return "corner" end
  return "modern"
end

-- Whether a menu is up, so the tracker steps aside. Our own screens and the
-- game's start menu set isMenu.
local function menuUp(game)
  local stack = type(game) == "table" and game.stack
  if type(stack) ~= "table" or type(stack.top) ~= "function" then return false end
  local ok, top = pcall(stack.top, stack)
  return ok and type(top) == "table" and top.isMenu == true
end

function Toast:draw(vp, game)
  if self.pinnedRows and vp and vp.gameWidth and vp.gameWidth > 0 and self.Modern and self.Modern.drawTracker
    and self.mod.options:get("tracker") ~= "off" and not menuUp(game)
    and not (self.busy and self.busy()) then
    local ok, rows = pcall(self.pinnedRows)
    if ok and rows and #rows > 0 then
      self.Modern.drawTracker(rows, vp, {
        theme = self.mod.options:get("menuTheme"), game = self.gameOf and self.gameOf() or nil,
        font = self.mod.options:get("menuFont"),
      })
    end
  end
  local cards = self:tickProgress()
  if #cards > 0 and vp and vp.gameWidth and vp.gameWidth > 0 and self.Modern and self.Modern.drawProgress then
    for i, card in ipairs(cards) do
      self.Modern.drawProgress(card[1], card[2], vp, {
        theme = self.mod.options:get("menuTheme"), game = self.gameOf and self.gameOf() or nil,
        font = self.mod.options:get("menuFont"), slot = i,
      })
    end
  end
  local c, shown = self:tick()
  if not c or not vp or not vp.gameWidth or vp.gameWidth <= 0 then return end
  local style = self:style()
  if style ~= "classic" and self.Modern then
    return self.Modern.drawToast(c, shown, vp, {
      style = style, theme = self.mod.options:get("menuTheme"),
      game = self.gameOf and self.gameOf() or nil, font = self.mod.options:get("menuFont"),
    })
  end
  -- Classic: Game Boy pixel space (160 x 144), scaled onto the window.
  local Font = self.mod.ui.Font
  local Text = self.Text
  local g = love.graphics
  g.push("all")
  g.translate(vp.gameX or 0, vp.gameY or 0)
  g.scale(vp.gameWidth / 160, vp.gameHeight / 144)
  -- Border, heading, one or two title lines, border, sliding down from
  -- above the screen. Long official titles wrap to a second line.
  local lines = Text.wrap(c.line, 18)
  if #lines > 2 then lines = { lines[1], Text.fit(lines[2], 17) .. "…" } end
  local height = 2 + 1 + math.max(1, #lines)
  local offset = math.floor((1 - shown) * -(height * 8))
  g.translate(0, offset)
  Font.drawBox(0, 0, 20, height)
  Text.draw(Font, c.heading, 1, 1)
  if c.right ~= "" then Text.drawRight(Font, c.right, 19, 1) end
  for i, line in ipairs(lines) do Text.draw(Font, line, 1, 1 + i) end
  g.pop()
end

function Toast:install()
  self.mod.hooks:wrap("render.hud", function(nextFn, game, vp, ...)
    local result = nextFn(game, vp, ...)
    local ok, err = pcall(self.draw, self, vp, game)
    if not ok and not self.warned then
      self.warned = true
      self.mod.log:warn("popup draw failed: %s", tostring(err))
    end
    return result
  end)
end

return Toast

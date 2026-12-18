-- ui/signin.lua
-- A sign-in screen for add-ons that need an account somewhere (Recomp
-- Achievements Online, for RetroAchievements). A username and a password,
-- typed on an on-screen keyboard with the D-pad, by touch, or on a real
-- keyboard. The password shows as dots, goes to the add-on's onDone in
-- memory, and is cleared here at once: this mod never writes it anywhere
-- and never goes online itself.
--
-- This file is the screen's state and keys; Modern.drawSignIn draws it.
--   D-pad   move over the keys        A       type the key
--   B       delete (close when empty) SELECT  username / password
--   START   sign in
-- On a real keyboard, once a key that isn't one of the game's buttons is
-- typed, every key types: Tab for the other field, Enter to sign in.
-- ------------------

local SignIn = {}

SignIn.MAX = 64
-- the keyboard's pages, ten keys a row; the last row is the same on each
SignIn.PAGES = {
  { name = "abc", rows = { "1234567890", "qwertyuiop", "asdfghjkl'", "zxcvbnm-_." } },
  { name = "ABC", rows = { "1234567890", "QWERTYUIOP", "ASDFGHJKL\"", "ZXCVBNM@#." } },
  { name = "#+=", rows = { "!?$%&*+=/\\", "()[]{}<>^~", ",;:`|", "@#-_." } },
}
SignIn.ACTIONS = { "page", "space", "delete", "done" }
SignIn.ACTION_LABELS = { page = "ABC", space = "Space", delete = "Del", done = "Sign in" }

-- US layout: a real keyboard's key names to characters, unshifted / shifted
local KEYS = {
  ["1"] = { "1", "!" }, ["2"] = { "2", "@" }, ["3"] = { "3", "#" }, ["4"] = { "4", "$" },
  ["5"] = { "5", "%" }, ["6"] = { "6", "^" }, ["7"] = { "7", "&" }, ["8"] = { "8", "*" },
  ["9"] = { "9", "(" }, ["0"] = { "0", ")" }, ["-"] = { "-", "_" }, ["="] = { "=", "+" },
  ["["] = { "[", "{" }, ["]"] = { "]", "}" }, ["\\"] = { "\\", "|" }, [";"] = { ";", ":" },
  ["'"] = { "'", "\"" }, [","] = { ",", "<" }, ["."] = { ".", ">" }, ["/"] = { "/", "?" },
  ["`"] = { "`", "~" }, space = { " ", " " },
}
for c in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do KEYS[c] = { c, c:upper() } end

function SignIn.new(o)
  o = o or {}
  return setmetatable({
    title = o.title or "Sign in",
    note = o.note,
    user = tostring(o.user or ""):sub(1, SignIn.MAX),
    pass = "",
    field = (o.user and o.user ~= "") and 2 or 1,
    page = 1, row = 1, col = 1,
    onDone = o.onDone, onCancel = o.onCancel,
    finished = false, message = nil,
  }, { __index = SignIn })
end

-- the keys of the current page: rows of characters, then the action row
function SignIn:rows()
  local out = {}
  for _, r in ipairs(SignIn.PAGES[self.page].rows) do
    local keys = {}
    for c in r:gmatch(".") do keys[#keys + 1] = c end
    out[#out + 1] = keys
  end
  out[#out + 1] = SignIn.ACTIONS
  return out
end

function SignIn:pageLabel()
  local nextPage = SignIn.PAGES[self.page % #SignIn.PAGES + 1]
  return nextPage.name
end

function SignIn:type(ch)
  local key = self.field == 1 and "user" or "pass"
  -- a username has no spaces or quotes
  if self.field == 1 and not ch:match("^[%w_%.%-]$") then
    self.message = "Usernames are letters, numbers, - _ and ."
    return
  end
  if #self[key] >= SignIn.MAX then return end
  self[key] = self[key] .. ch
  self.message = nil
end

function SignIn:delete()
  local key = self.field == 1 and "user" or "pass"
  if self[key] == "" then
    -- B on an empty password goes back to the username; on an empty
    -- username it closes
    if self.field == 2 then self.field = 1 return end
    return self:cancel()
  end
  self[key] = self[key]:sub(1, -2)
end

function SignIn:switch()
  self.field = self.field == 1 and 2 or 1
  self.message = nil
end

function SignIn:clear()
  self.pass = ""
end

function SignIn:cancel()
  self:clear()
  self.finished = true
  if self.onCancel then pcall(self.onCancel) end
end

function SignIn:done()
  if self.user == "" then self.field, self.message = 1, "Type your username" return end
  if self.pass == "" then self.field, self.message = 2, "Type your password" return end
  local user, pass = self.user, self.pass
  -- out of this screen before anything else runs
  self:clear()
  self.finished = true
  if self.onDone then pcall(self.onDone, user, pass) end
end

-- what's under the cursor
function SignIn:current()
  local rows = self:rows()
  local row = rows[self.row]
  self.col = math.max(1, math.min(self.col, #row))
  return row[self.col], self.row == #rows
end

function SignIn:press(key, isAction)
  if isAction then
    if key == "page" then self.page = self.page % #SignIn.PAGES + 1
    elseif key == "space" then self:type(" ")
    elseif key == "delete" then self:delete()
    elseif key == "done" then self:done() end
  else
    self:type(key)
  end
end

-- D-pad: rows can be different lengths, so the column is kept in range
function SignIn:move(dr, dc)
  local rows = self:rows()
  if dr ~= 0 then
    local fromLen = #rows[self.row]
    self.row = (self.row - 1 + dr) % #rows + 1
    local toLen = #rows[self.row]
    -- keep roughly the same spot across rows of different widths
    if fromLen ~= toLen then self.col = math.floor((self.col - 1) * toLen / fromLen) + 1 end
  end
  if dc ~= 0 then self.col = (self.col - 1 + dc) % #rows[self.row] + 1 end
end

-- GB buttons, one press each (from the screen's update)
function SignIn:button(b)
  if self.finished then return end
  if b == "up" then self:move(-1, 0)
  elseif b == "down" then self:move(1, 0)
  elseif b == "left" then self:move(0, -1)
  elseif b == "right" then self:move(0, 1)
  elseif b == "a" then self:press(self:current())
  elseif b == "b" then self:delete()
  elseif b == "select" then self:switch()
  elseif b == "start" then self:done() end
end

-- A real keyboard (input.key). Returns true when the key was ours.
-- bound: the key is one of the buttons this screen uses (Z for A, WASD for
-- the D-pad). Those stay buttons, so a handheld whose buttons send keys
-- still works the on-screen keyboard. Once a key that isn't a button is
-- typed, it's a real keyboard and every key types: the button letters just
-- before it are typed too (a name starting "sa" shouldn't lose the "sa").
SignIn.CATCH_UP = 0.75 -- seconds between keys
SignIn.BUTTONS = { up = true, down = true, left = true, right = true, a = true, b = true,
                   start = true, select = true }

function SignIn:key(name, shift, bound, now)
  if self.finished then return false end
  now = now or 0
  local k = KEYS[name]
  if bound and not self.keyboard then
    if k then
      local recent = self.asButtons
      if not recent or now - recent.at > SignIn.CATCH_UP then
        recent = { at = now, snap = { self.user, self.pass, self.field, self.page, self.row, self.col }, chars = {} }
        self.asButtons = recent
      end
      recent.at = now
      recent.chars[#recent.chars + 1] = shift and k[2] or k[1]
    end
    return false
  end
  if not bound and k and not self.keyboard then
    self.keyboard = true
    local recent = self.asButtons
    if recent and now - recent.at <= SignIn.CATCH_UP then
      local sn = recent.snap
      self.user, self.pass, self.field, self.page, self.row, self.col = sn[1], sn[2], sn[3], sn[4], sn[5], sn[6]
      for _, ch in ipairs(recent.chars) do self:type(ch) end
    end
    self.asButtons = nil
  end
  if name == "backspace" then self:delete() return true end
  if name == "return" or name == "kpenter" then self:done() return true end
  if name == "tab" then self:switch() return true end
  if name == "escape" then self:cancel() return true end
  if k then self:type(shift and k[2] or k[1]) return true end
  return false
end

-- A tap on a key the drawing laid out: { x, y, w, h, row, col, field }
function SignIn:tap(hits, x, y)
  if self.finished then return false end
  for _, h in ipairs(hits or {}) do
    if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then
      if h.field then self.field = h.field return true end
      self.row, self.col = h.row, h.col
      self:press(self:current())
      return true
    end
  end
  return false
end

-- ------------------ the screen, the keyboard and touch
SignIn.SCREEN_ID = "recomp_achievements.signin"

-- Registers the screen and the input hooks. Called at entry time.
function SignIn.install(mod, engine, Modern)
  local open -- the form on screen, or nil
  SignIn.available = Modern ~= nil and mod.content and mod.content.screens ~= nil
  if not SignIn.available then return end

  mod.content.screens:register(SignIn.SCREEN_ID, {
    new = function(game)
      return Modern.newSignIn({ mod = mod, engine = engine, game = game, form = open })
    end,
  })

  -- typed keys go to the form, not the game, while it's open. Arrows and
  -- anything we don't type still reach the game, so the D-pad works.
  mod.hooks:wrap("input.key", function(nextFn, game, ev)
    if open and not open.finished and type(ev) == "table" and ev.phase == "pressed" then
      local kb = love and love.keyboard
      local shift = kb and kb.isDown and kb.isDown("lshift", "rshift") or false
      local input = game and game.input
      local action = type(input) == "table" and type(input.keyBindings) == "table"
        and input.keyBindings[ev.key]
      local timer = love and love.timer
      local now = timer and timer.getTime and timer.getTime() or os.clock()
      if open:key(ev.key, shift, SignIn.BUTTONS[action] == true, now) then return end
    end
    return nextFn(game, ev)
  end)

  mod.hooks:wrap("input.pointer", function(nextFn, game, ev)
    if open and not open.finished and type(ev) == "table" then
      if ev.phase == "pressed" then open:tap(open.hits, ev.x or 0, ev.y or 0) end
      return true
    end
    return nextFn(game, ev)
  end)

  -- opts: { title, note, user, onDone(user, password), onCancel() }
  function SignIn.prompt(game, opts)
    if open and not open.finished then return nil, "busy" end
    local form = SignIn.new(opts)
    local done, cancel = form.onDone, form.onCancel
    form.onDone = function(...) open = nil; if done then return done(...) end end
    form.onCancel = function(...) open = nil; if cancel then return cancel(...) end end
    open = form
    local ok, err = pcall(mod.ui.push, game, SignIn.SCREEN_ID)
    if not ok then
      open = nil
      return nil, tostring(err)
    end
    return true
  end
end

return SignIn

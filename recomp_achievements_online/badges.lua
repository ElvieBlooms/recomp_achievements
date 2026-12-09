-- badges.lua
-- RetroAchievements' badge art for the menu and popups. The catalogs
-- already carry each achievement's badge number; the pictures are public at
-- media.retroachievements.org, the same place emulators get them. Nothing
-- about you goes with the request, only which picture.
--
-- One download at a time, a short gap between them, kept in this save's
-- storage so each one is only fetched once. A badge that fails isn't asked
-- for again this session. Pure apart from what main.lua plugs in:
--   fetch   get(url) -> handle | nil, why; poll(handle); release(handle)
--   decode  decode(bytes) -> a drawable image, or nil
--   cache   read(key) -> bytes | nil; write(key, bytes)
-- ------------------

local Badges = {}

Badges.URL = "https://media.retroachievements.org/Badge/%s.png"
Badges.GAP = 0.25
-- RA's badges are 64x64 and a few KB; anything far bigger isn't one
Badges.MAX_BYTES = 256 * 1024
local PNG = "\137PNG\r\n\26\n"

function Badges.valid(id)
  return type(id) == "string" and id:match("^%d+$") ~= nil and #id <= 12
end

function Badges.isPng(bytes)
  return type(bytes) == "string" and #bytes <= Badges.MAX_BYTES and bytes:sub(1, 8) == PNG
end

function Badges.new(o)
  return setmetatable({
    fetch = o.fetch, decode = o.decode, cache = o.cache,
    now = o.now or os.clock,
    images = {}, failed = {}, queue = {}, queued = {}, current = nil, waitUntil = 0,
  }, { __index = Badges })
end

-- Ask for one; `soon` puts it at the front (it's on screen now).
function Badges:want(id, soon)
  if not Badges.valid(id) or self.images[id] or self.failed[id] or self.queued[id] then return end
  self.queued[id] = true
  if soon then table.insert(self.queue, 1, id) else self.queue[#self.queue + 1] = id end
end

-- What the menu draws with: the image, or nil (and it's asked for).
function Badges:image(id)
  local img = self.images[id]
  if img then return img end
  self:want(id, true)
  return nil
end

-- Queue a whole game's badges, earned ones first.
function Badges:prefetch(rows)
  local later = {}
  for _, row in ipairs(rows or {}) do
    if row.badge then
      if row.unlocked then self:want(tostring(row.badge)) else later[#later + 1] = tostring(row.badge) end
    end
  end
  for _, id in ipairs(later) do self:want(id) end
end

function Badges:store(id, bytes, fromCache)
  local ok, img = pcall(self.decode, bytes)
  if ok and img then
    self.images[id] = img
    if not fromCache and self.cache then pcall(self.cache.write, "badges/" .. id, bytes) end
    return true
  end
  self.failed[id] = true
  return false
end

-- Every frame.
function Badges:update()
  if self.current then
    local r = self.fetch.poll(self.current.handle) or { status = "error" }
    if r.status == "pending" then return end
    pcall(self.fetch.release, self.current.handle)
    local id = self.current.id
    self.current = nil
    if r.status == "ok" and Badges.isPng(r.body) then
      self:store(id, r.body)
    else
      self.failed[id] = true
    end
    self.waitUntil = self.now() + Badges.GAP
    return
  end
  if self.now() < self.waitUntil then return end
  while #self.queue > 0 do
    local id = table.remove(self.queue, 1)
    self.queued[id] = nil
    if not (self.images[id] or self.failed[id]) then
      -- kept from an earlier session: no download
      local okC, bytes = false, nil
      if self.cache then okC, bytes = pcall(self.cache.read, "badges/" .. id) end
      if okC and Badges.isPng(bytes) and self:store(id, bytes, true) then
        -- one a frame, so a big cache doesn't stall a frame
        return
      end
      if not self.fetch then return end
      local handle = self.fetch.get(Badges.URL:format(id))
      if not handle then
        -- the engine's in-flight limit: try again shortly
        self:want(id, true)
        self.waitUntil = self.now() + 1
        return
      end
      self.current = { id = id, handle = handle }
      return
    end
  end
end

return Badges

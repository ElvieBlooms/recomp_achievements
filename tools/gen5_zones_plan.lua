-- tools/gen5_zones_plan.lua
-- An e2e plan (tests/e2e/run_e2e.sh black tools/gen5_zones_plan.lua 95) that
-- writes zones_dump.lua: for every zone of the open Black or White, its place
-- name, the map trainers (number, name, the flag that hides them), the item
-- balls' flags and the hidden items' flags, read through the engine's own
-- field data (src/world/game5/WorldAPI.lua overview reads the same lists).
-- tools/gen5_data.py turns that into data/gen5_bw.lua.
-- ------------------
return function(ctx)
  local mod = ctx.mod
  local function wait(s) local t0 return function(_, c) if not t0 then t0 = c.t end; if c.t - t0 >= s then t0 = nil return true end end end
  local function field()
    local ok, here = pcall(mod.world.current, mod.world)
    return ok and type(here) == "table" and here.mapId ~= nil
  end
  return {
    wait(4),
    function(game, c)
      if field() then return true end
      c.k = (c.k or 0) + 1
      if c.k % 40 == 1 then pcall(mod.input.tap, mod.input, game, "a") end
    end,
    wait(2),
    function()
      local g = mod.game
      local f = g.field
      local Rewards = require("src.core.game5.script.Rewards")
      local Trainers = require("src.core.game5.script.Trainers")
      local out = { "return {" }
      local count = 0
      for n = 0, 800 do
        local ok, map = pcall(f.mapName, f, n)
        local zok, zone = false, nil
        if ok and map then zok, zone = pcall(f.zone, f, map) end
        if zok and zone then
          count = count + 1
          local place = ""
          pcall(function() place = g.text:get(89, zone.place) or "" end)
          local tr, it, hid = {}, {}, {}
          for _, actor in ipairs(zone.list or {}) do
            local okn, num = pcall(Trainers.number, actor)
            if okn and num then
              local nm = ""
              pcall(function() nm = g.text:get(190, num) or "" end)
              local cls = ""
              tr[#tr + 1] = ("{%d,%q,%d}"):format(num, nm, actor.flag or 0)
            end
            if actor.script and actor.script >= 7000 and actor.script <= 7305 then
              it[#it + 1] = tostring(actor.flag or 0)
            end
          end
          for _, sign in ipairs(zone.signs or {}) do
            if sign.script and sign.script >= 8000 and sign.script <= 8176 then
              local okh, fl = pcall(Rewards.hiddenFlag, g.cart, sign.script)
              hid[#hid + 1] = tostring(okh and fl or 0)
            end
          end
          out[#out + 1] = ("  [%d] = { place = %q, trainers = {%s}, items = {%s}, hidden = {%s} },"):format(
            n, tostring(place), table.concat(tr, ","), table.concat(it, ","), table.concat(hid, ","))
        end
      end
      out[#out + 1] = "}"
      love.filesystem.write("zones_dump.lua", table.concat(out, "\n"))
      ctx.log("zones %d", count)
      return true
    end,
  }
end

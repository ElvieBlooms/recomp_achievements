-- tests/e2e/plans/ds_smoke.lua
-- HeartGold, SoulSilver, Black or White: Continue into the field, then open
-- the START menu and TROPHIES, with screenshots of each.
-- ------------------
return function(ctx)
  local mod = ctx.mod
  local function wait(s) local t0 return function(_, c) if not t0 then t0 = c.t end; if c.t - t0 >= s then t0 = nil return true end end end
  local function shot(name) return function()
    love.graphics.captureScreenshot(function(img) img:encode("png", "e2e_" .. name .. ".png") end)
    return true end end
  local function tap(b) return function(game) pcall(mod.input.tap, mod.input, game, b) return true end end
  local function field()
    local ok, here = pcall(mod.world.current, mod.world)
    return ok and type(here) == "table" and here.mapId ~= nil
  end
  return {
    wait(4), shot("title"),
    function(game, c)
      if field() then return true end
      c.k = (c.k or 0) + 1
      if c.k % 40 == 1 then pcall(mod.input.tap, mod.input, game, "a") end
    end,
    wait(3), shot("field"),
    function()
      local ach = mod:find("recomp_achievements")
      local ex = ach and ach.exports
      ctx.log("core loaded: %s", tostring(ex ~= nil))
      if ex and ex.status then
        local ok, st = pcall(ex.status)
        ctx.log("status: %s", ok and type(st) == "table" and tostring(st.game) .. " " .. tostring(st.total) or tostring(st))
      end
      return true
    end,
    tap("x"), wait(1.5), shot("startmenu"),
    function(game)
      local items = {}
      local ok = pcall(function()
        local Runtime = require("src.mods.Runtime")
        items = Runtime.call("ui.start_menu.items", function(_, it) return it end, game, {}) or {}
      end)
      for _, it in ipairs(items) do ctx.log("row %s %s", tostring(it.id), tostring(it.label)) end
      for _, it in ipairs(items) do
        if it.label == "TROPHIES" then ctx.log("opening TROPHIES"); it.onSelect() end
      end
      return true
    end,
    wait(2), shot("trophies"), tap("down"), wait(0.5), tap("down"), wait(0.5), shot("trophies2"),
    tap("b"), wait(1), shot("closed"),
  }
end

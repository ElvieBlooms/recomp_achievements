-- tests/e2e/plans/ra_signin_screen.lua
-- RA SIGN IN for real: SEND TO RA on with no sign-in set up, opens RA SIGN
-- IN from the START menu and types the username and password on a real
-- keyboard. Run a copy, outside the repo, with @@RA_USER@@ and @@RA_PASS@@
-- replaced by a test account's details, and delete the copy and the run
-- folder's plan.lua afterwards. Then it waits for the add-on to sign in.
-- ------------------
return function(ctx)
  local mod = ctx.mod
  -- filled in by the one running it, in a copy outside the repo
  local creds = "@@RA_USER@@\n@@RA_PASS@@\n"
  local user, pass = creds:match("^([^\n]*)\n([^\n]*)")
  user, pass = user or "", pass or ""
  local function wait(s) local t0 return function(_, c) if not t0 then t0 = c.t end; if c.t - t0 >= s then t0 = nil return true end end end
  local function shot(name) return function()
    love.graphics.captureScreenshot(function(img) img:encode("png", "e2e_" .. name .. ".png") end)
    return true end end
  local KEY = { a = "z", b = "x", start = "escape", select = "tab", up = "up", down = "down", left = "left", right = "right" }
  local function key(k) local t0 return function(_, c)
    if not t0 then t0 = c.t; love.event.push("keypressed", k, k, false) return false end
    if c.t - t0 > 0.06 then love.event.push("keyreleased", k, k); t0 = nil return true end end end
  local function tap(b) return key(KEY[b]) end
  local function typed(s)
    local steps = {}
    for ch in s:gmatch(".") do steps[#steps + 1] = key(ch); steps[#steps + 1] = wait(0.05) end
    return steps
  end
  local function top(game)
    local st = game.stack
    if st and st.states then return st.states[#st.states] end
    if st and st.top then local ok, t = pcall(st.top, st) return ok and t or nil end
  end
  local plan = {
    function(game)
      local L = game.mods or (mod.game and mod.game.mods)
      L.modOptions.recomp_achievements_online = { raSend = true, onlineScores = false, raBadges = false }
      L.modOptions.recomp_achievements = L.modOptions.recomp_achievements or {}
      L.modOptions.recomp_achievements.raMode = "on"
      return true
    end,
    wait(3), tap("start"), wait(5), tap("a"), wait(4),
    function(game)
      if game.phase == "field" then return true end
      ctx.k = (ctx.k or 0) + 1
      if ctx.k % 100 == 1 then love.event.push("keypressed", "z", "z", false) end
      if ctx.k % 100 == 8 then love.event.push("keyreleased", "z", "z") end
    end,
    wait(5), tap("start"), wait(1),
    function()
      local SM = require("src.ui.game3.start_menu")
      ctx.downs = 0
      for i, e in ipairs(SM and SM.ENTRIES or {}) do
        ctx.log("entry %d %s", i, tostring(e.label))
        if e.label == "RA SIGN IN" then ctx.downs = i - (SM.cursor or 1) end
      end
      ctx.log("downs %d", ctx.downs)
      return true
    end,
    function()
      if ctx.downs <= 0 then return true end
      ctx.dk = (ctx.dk or 0) + 1
      if ctx.dk % 12 == 1 then love.event.push("keypressed", "down", "down", false) end
      if ctx.dk % 12 == 5 then love.event.push("keyreleased", "down", "down"); ctx.downs = ctx.downs - 1 end
    end,
    wait(0.3), shot("signin_menu"), tap("a"), wait(1), shot("signin_open"),
    function(game) ctx.log("screen up: %s", tostring(top(game) and top(game).signIn ~= nil)) return true end,
    -- the D-pad: A on the first key types "1", B takes it back
    tap("a"), wait(0.2), shot("signin_dpad"), tap("b"), wait(1),
  }
  for _, s in ipairs(typed(user)) do plan[#plan + 1] = s end
  plan[#plan + 1] = key("tab")
  for _, s in ipairs(typed(pass)) do plan[#plan + 1] = s end
  for _, s in ipairs({
    wait(0.3), shot("signin_typed"),
    function(game)
      local t = top(game)
      ctx.log("typed user ok=%s, password length ok=%s", tostring(t and t.signIn and t.signIn.user == user),
        tostring(t and t.signIn and #t.signIn.pass == #pass))
      return true
    end,
    key("return"), wait(1), shot("signin_closed"),
    function(game) ctx.log("screen closed: %s", tostring(not (top(game) and top(game).signIn))) return true end,
    wait(15),
    function(game)
      local ra = game.save and game.save.modData and game.save.modData.recomp_achievements_online
      ra = ra and ra.ra
      for u, a in pairs(ra and ra.users or {}) do
        local n = 0
        for _ in pairs(a.sent or {}) do n = n + 1 end
        ctx.log("account %s: %d sent", u, n)
      end
      ctx.log("%d waiting", #(ra and ra.pending or {}))
      return true
    end,
    tap("start"), wait(1), shot("startmenu_after"),
    function()
      local SM = require("src.ui.game3.start_menu")
      local still = false
      for _, e in ipairs(SM and SM.ENTRIES or {}) do if e.label == "RA SIGN IN" then still = true end end
      ctx.log("RA SIGN IN still offered: %s", tostring(still))
      return true
    end,
    tap("b"), wait(0.5),
  }) do plan[#plan + 1] = s end
  return plan
end

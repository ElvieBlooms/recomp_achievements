-- tests/e2e/plans/ra_send.lua
-- SEND TO RA for real: turns it and RA MODE on, continues the save, and
-- gives the online add-on time to sign in from the imported sign-in file
-- and send the save's earned RA-list achievements in casual. Logs what the
-- save then records as sent, refused and waiting. Needs E2E_FILES with
-- mods/recomp_achievements_online/baseroms/ra_signin.txt in it (never in
-- the repo), and a test RetroAchievements account.
-- ------------------
return function(ctx)
  local mod = ctx.mod
  local function wait(s) local t0 return function(_, c) if not t0 then t0 = c.t end; if c.t - t0 >= s then t0 = nil return true end end end
  local KEY = { a = "z", start = "escape" }
  local function tap(b) local t0 return function(_, c)
    if not t0 then t0 = c.t; love.event.push("keypressed", KEY[b], KEY[b], false) return false end
    if c.t - t0 > 0.12 then love.event.push("keyreleased", KEY[b], KEY[b]); t0 = nil return true end end end
  local function record(tag) return function(game)
    local ra = game.save and game.save.modData and game.save.modData.recomp_achievements_online
    ra = ra and ra.ra
    if not ra then ctx.log("%s: nothing recorded", tag) return true end
    ctx.log("%s: %d waiting", tag, #(ra.pending or {}))
    for user, a in pairs(ra.users or {}) do
      local sent, refused = 0, 0
      for id in pairs(a.sent or {}) do sent = sent + 1; ctx.log("  %s sent %s", user, id) end
      for id, why in pairs(a.refused or {}) do refused = refused + 1; ctx.log("  %s refused %s: %s", user, id, why) end
      ctx.log("  %s: %d sent, %d refused, earlier ones queued=%s", user, sent, refused, tostring(a.back))
    end
    return true end end
  return {
    function(game)
      local L = game.mods or (mod.game and mod.game.mods)
      L.modOptions.recomp_achievements_online = { raSend = true, onlineScores = false, raBadges = false }
      L.modOptions.recomp_achievements = L.modOptions.recomp_achievements or {}
      L.modOptions.recomp_achievements.raMode = "on"
      return true
    end,
    wait(3), tap("start"), wait(5), tap("a"), wait(4),
    function(game, c)
      if game.phase == "field" then return true end
      ctx.k = (ctx.k or 0) + 1
      if ctx.k % 100 == 1 then love.event.push("keypressed", "z", "z", false) end
      if ctx.k % 100 == 8 then love.event.push("keyreleased", "z", "z") end
    end,
    function() local a = mod.find("recomp_achievements").exports
      local n = 0
      for _, r in ipairs(a.list({ source = "core", unlocked = true })) do
        if r.official then n = n + 1; ctx.log("earned on RA's list: %s ra=%s game=%s loose=%s", r.key, tostring(r.raId), tostring(r.raGameId), tostring(r.loose)) end
      end
      ctx.log("%d earned on RA's list", n)
      return true end,
    wait(10), record("after 10s"), wait(20), record("after 30s"), wait(20), record("after 50s"),
  }
end

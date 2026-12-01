-- WallJump: the wall-jump off a climb or wall-run, caught by the next wall and chainable between
-- facing walls (C2WS-T11), moved out of init.lua by C2WS-T84. Install(mod) puts the wall-jump
-- tunables, the live wall-jump state and WallJump on the mod object.

local VecMath = require("modules/VecMath")
local States = require("modules/StateMachine").States
local vec4, flatUnit = VecMath.vec4, VecMath.flatUnit

local WallJump = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by WallJump.Install

-- The wall-jump tunables and live state. Install puts each on the mod object.
local fields = {}

-- Wall-jump (C2WS-T11) tunables. Speeds in m/s, times in seconds, distances in metres.
fields.walljump = {
  OutwardForce = 6.0,    -- launch speed along the wall normal (away from the wall)
  UpwardForce = 7.0,     -- launch speed straight up
  RunCarry = 1.0,        -- fraction of the wall-run's along-wall speed kept on a jump off a run
  ChainWindow = 0.6,     -- a jump this soon after landing a wall-jump on a facing wall is a chain
  Cooldown = 0.35,       -- minimum time between two wall-jumps; a chain is never blocked by it
  FacingDot = 0.5,       -- landing wall counts as facing the launch wall if nLand . nLaunch <= -this
  MinApproachDot = 0.3,  -- in flight, only walls V is moving into (dir . n <= -this) catch her
  CatchDistance = 0.9,   -- in-flight wall probe reach (plus this tick's travel)
  MinFlightTime = 0.08,  -- don't catch a wall this early in the flight (the launch wall)
  probeHeight = 1.2,     -- in-flight wall probe starts this far above V's feet
  minWallNormal2D = 0.5, -- hit normals flatter than this (floors, ledges) are not walls
}

-- Live wall-jump state. Written by WallJump, the in-flight landing check, and onUpdate.
fields.wj = {
  clock = 0.0,           -- seconds of enabled onUpdate time; the timeline for windows/cooldown
  flying = false,        -- true from a wall-jump until V lands on a wall, the ground, or anything else
  flightTime = 0.0,
  launchNormal = nil,    -- Vector4 flat normal of the wall jumped off
  launchZ = 0.0,         -- V's feet height at launch, for the per-jump height readout
  lastJumpAt = nil,      -- wj.clock of the last wall-jump
  landedAt = nil,        -- wj.clock when a wall-jump flight was caught by a wall
  landedFacing = false,  -- ... and whether that wall roughly faced the launch wall (chain-eligible)
  chainCount = 0,        -- consecutive chained wall-jumps (0 = the last jump was not a chain)
  jumpCount = 0,
  lastResult = "(none yet)",
  lastLanding = "(none yet)",
}

-- ---------------------------------------------------------------------------------------------
-- Wall-jump (C2WS-T11)
--
-- Jump while CLIMBING or WALLRUNNING leaves that state and launches V with
-- wallNormal * OutwardForce + (0, 0, UpwardForce) (plus the run's along-wall speed when jumping off
-- a wall-run), flown by the web-sling momentum carry so every jump is the same deterministic arc.
-- While that flight lasts, a probe along V's horizontal velocity (ExecuteSmartRaycast, C2WS-T4)
-- catches the next wall she flies into and latches her onto it (CLIMBING). If that wall roughly
-- faces the one she jumped off, a jump within ChainWindow of the landing is a chain: the Cooldown
-- that otherwise spaces wall-jumps out never blocks it. See docs/DESIGN.md.
-- ---------------------------------------------------------------------------------------------

--- Wall-jumps off the current wall. Only acts while CLIMBING or WALLRUNNING. Returns true if V
-- jumped; false (V stays on the wall) when blocked by the cooldown or there is no wall to jump off.
function WallJump.Jump()
  local state = WebSlinger.state
  if state ~= States.CLIMBING and state ~= States.WALLRUNNING then return false end
  local wj, cfg, s = WebSlinger.wj, WebSlinger.walljump, WebSlinger.swing
  local player = Game.GetPlayer()
  if player == nil then return false end

  local n, pos, bx, by
  if state == States.CLIMBING then
    local c = WebSlinger.climbing
    if c.pos == nil or c.normal == nil then return false end
    n, pos, bx, by = c.normal, c.pos, 0.0, 0.0
  else
    local r = WebSlinger.run
    if r.normal == nil or r.dir == nil then return false end
    n = r.normal
    pos = (r.teleportMode and r.pos) or player:GetWorldPosition()
    bx, by = r.dir.x * r.speed * cfg.RunCarry, r.dir.y * r.speed * cfg.RunCarry
  end

  local now = wj.clock
  local chain = wj.landedFacing and wj.landedAt ~= nil and (now - wj.landedAt) <= cfg.ChainWindow
  if not chain and wj.lastJumpAt ~= nil and (now - wj.lastJumpAt) < cfg.Cooldown then
    wj.lastResult = string.format("blocked by cooldown (%.2f s since last jump)", now - wj.lastJumpAt)
    return false
  end

  local vel = { x = bx + n.x * cfg.OutwardForce, y = by + n.y * cfg.OutwardForce, z = cfg.UpwardForce }
  local launchNormal = Vector4.new(n.x, n.y, 0.0, 0.0)
  local from = state == States.CLIMBING and "climb" or "wall-run"
  if state == States.CLIMBING then
    WebSlinger.ExitClimb("wall-jump", vel)
  else
    WebSlinger.EndWallRun("wall-jump", false)
    s.pos = vec4(pos.x, pos.y, pos.z)
    s.vel = { x = vel.x, y = vel.y, z = vel.z }
    s.estVel = { x = vel.x, y = vel.y, z = vel.z }
    s.carry, s.carryTime = true, 0.0
  end

  wj.chainCount = chain and wj.chainCount + 1 or 0
  wj.jumpCount = wj.jumpCount + 1
  wj.lastJumpAt = now
  wj.landedAt, wj.landedFacing = nil, false
  wj.flying, wj.flightTime = true, 0.0
  wj.launchNormal, wj.launchZ = launchNormal, pos.z
  wj.lastResult = string.format("#%d off %s%s", wj.jumpCount, from,
    chain and string.format(" (chain x%d)", wj.chainCount) or "")
  print("[WebSlinger] wall-jump " .. wj.lastResult)
  WebSlinger.PlayImpactFeedback(WebSlinger.polish.JumpScale, "wall-jump launch")  -- C2WS-T13
  return true
end

--- One wall-jump tick (onUpdate, before the web-sling tick so the catch probe runs before the
-- carry's collision would slide V along the wall): advances the wall-jump clock and, during a
-- wall-jump flight, catches the next wall V flies into and latches her onto it.
local function updateWallJump(dt)
  local wj, cfg, s = WebSlinger.wj, WebSlinger.walljump, WebSlinger.swing
  wj.clock = wj.clock + dt
  if not wj.flying then return end
  if WebSlinger.state ~= States.NONE or not s.carry or s.pos == nil or s.vel == nil then
    -- Landed on the ground, re-slung, carry timed out, or something else took over.
    wj.flying = false
    return
  end

  wj.flightTime = wj.flightTime + dt
  if wj.flightTime < cfg.MinFlightTime then return end
  local v = s.vel
  local dir = flatUnit(v)
  if dir == nil then return end
  local speed2D = math.sqrt(v.x * v.x + v.y * v.y)

  local origin = vec4(s.pos.x, s.pos.y, s.pos.z + cfg.probeHeight)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin, dir, cfg.CatchDistance + speed2D * dt)
  if not hit then return end
  local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
  if n2 < cfg.minWallNormal2D then return end
  local n = Vector4.new(hitNormal.x / n2, hitNormal.y / n2, 0.0, 0.0)
  if dir.x * n.x + dir.y * n.y > -cfg.MinApproachDot then return end  -- grazing, not flying into it

  local ln = wj.launchNormal
  local facing = ln ~= nil and (n.x * ln.x + n.y * ln.y) <= -cfg.FacingDot
  wj.flying = false
  s.carry = false
  WebSlinger.TriggerWallLatch(n, hitPos, { x = v.x, y = v.y, z = v.z })
  if WebSlinger.state == States.CLIMBING then
    wj.landedAt, wj.landedFacing = wj.clock, facing
    wj.lastLanding = string.format("%s wall after %.2f s, %+.1f m vs launch%s",
      facing and "facing" or "other", wj.flightTime, s.pos.z - wj.launchZ,
      facing and string.format(" (chain window %.2f s)", cfg.ChainWindow) or "")
  else
    wj.lastLanding = "caught a wall but the latch failed"
  end
  print("[WebSlinger] wall-jump landing: " .. wj.lastLanding)
end

--- The wall-jump's section of the settings window: the flight, the chain, the last jump and landing.
function WallJump.DrawOverlay()
  local wj, wjc = WebSlinger.wj, WebSlinger.walljump
  ImGui.Text("Wall-jump: press jump while climbing or wall-running")
  ImGui.Text(string.format("Flying: %s   Chain: x%d   Jumps: %d", tostring(wj.flying), wj.chainCount, wj.jumpCount))
  if wj.landedAt ~= nil and wj.landedFacing then
    ImGui.Text(string.format("Chain window: %.2f s left", math.max(0.0, wjc.ChainWindow - (wj.clock - wj.landedAt))))
  end
  ImGui.Text("Last wall-jump: " .. tostring(wj.lastResult))
  ImGui.Text("Last wall-jump landing: " .. tostring(wj.lastLanding))
  wjc.OutwardForce = ImGui.SliderFloat("Wall-jump outward force", wjc.OutwardForce, 0.0, 15.0)
  wjc.UpwardForce = ImGui.SliderFloat("Wall-jump upward force", wjc.UpwardForce, 0.0, 15.0)
  wjc.ChainWindow = ImGui.SliderFloat("Wall-jump chain window", wjc.ChainWindow, 0.1, 2.0)
  wjc.Cooldown = ImGui.SliderFloat("Wall-jump cooldown", wjc.Cooldown, 0.0, 2.0)
end

WallJump.Update = updateWallJump

--- Puts the wall-jump tunables, live state and WallJump on the mod object.
function WallJump.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
  mod.WallJump = WallJump.Jump
end

return WallJump

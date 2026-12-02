-- WallRun: the wall-run (C2WS-T9) with its drop-off (C2WS-T10), and the two manual Jump probes
-- that share its tunables: the side wall-run and the head-on latch (C2WS-T21). Moved out of init.lua
-- by C2WS-T84. Install(mod, input) puts the wall-run tunables and live state, EndWallRun,
-- InitiateWallRun, UpdateWallHangPhysics, TryManualWallRun and TryManualWallLatch on the mod
-- object, sets WALLRUNNING's hooks, and takes modules/Input.lua's table for the brake axis.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local States = require("modules/StateMachine").States
local vec4, flatUnit = VecMath.vec4, VecMath.flatUnit
local placeV = PlayerGlue.Teleport
-- V's velocity through her locomotion component (C2WS-T82: PlayerGlue).
local setLinearVelocity = PlayerGlue.SetLinearVelocity

local WallRun = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by WallRun.Install
local Input = nil      -- modules/Input.lua's table (move axes), handed over by WallRun.Install

-- The wall-run tunables and live state. Install puts each on the mod object.
local fields = {}

-- Wall-run (C2WS-T9) tunables. Speeds in m/s, times in seconds, distances in metres.
fields.wallrun = {
  MinWallRunSpeed = 15.0,       -- speed floor for a manual (jump) wall-run; swing entries keep their speed
  StickyForce = 1.5,            -- velocity pushed into the wall every tick so V can't drift off it
  AntiGravityZ = 2.5,           -- vertical velocity pinned for the whole run (no sag, slight rise)
  CameraTiltDeg = 10.0,         -- camera roll on entry, away from the wall
  CameraTiltTime = 0.3,         -- blend time of the tilt in and back to neutral
  WallRunMaxDuration = 3.0,     -- seconds from InitiateWallRun until V drops off (C2WS-T10)
  SpeedCheckGrace = 0.25,       -- seconds after entry before the measured-speed drop-off is checked
  BrakeDecel = 12.0,            -- m/s^2 shed from the run speed while V holds back (MoveY < 0)
  BrakeInputThreshold = 0.5,    -- MoveY at or below -this counts as holding back
  WallProbeDistance = 1.6,      -- per-tick "still on the wall" probe reach, into the wall
  WallStandoff = 0.45,          -- teleport fallback keeps V's centre this far off the wall plane
  BlockedProbeDistance = 1.0,   -- an obstacle this close ahead along the run ends it
  probeHeight = 1.2,            -- metres above V's feet the wall probes start
  minWallNormal2D = 0.5,        -- hit normals flatter than this (floors, ledges) are not walls
  ManualTriggerDistance = 1.5,  -- jump-key side probes reach this far left/right of V
  ManualMaxFacingDot = 0.8,     -- |aim heading . wallNormal| above this = wall ahead, not to the side
  ManualLatchDistance = 1.5,    -- jump-key head-on probe reach straight ahead of V (C2WS-T21)
  UseLocomotionVelocity = true, -- false = drive V by teleport each tick instead of SetLinearVelocity
  AirborneLatchWindow = 0.6,    -- seconds a declined jump press keeps retrying the head-on latch
                                -- probe while V is airborne, so a running jump started beyond
                                -- ManualLatchDistance still catches the wall once close enough
                                -- mid-flight instead of only at the instant of the press (C2WS-T27)
}

-- Live wall-run state. Written by InitiateWallRun, UpdateWallHangPhysics and the WALLRUNNING hooks.
fields.run = {
  normal = nil,         -- Vector4 flat unit wall normal (out of the wall), refreshed every tick
  dir = nil,            -- Vector4 flat unit run direction along the wall
  speed = 0.0,          -- run speed along the wall, fixed at entry
  side = 0,             -- +1 wall on V's right, -1 on her left
  time = 0.0,           -- seconds since InitiateWallRun; the run ends at WallRunMaxDuration
  measuredSpeed = 0.0,  -- V's measured horizontal speed this tick (C2WS-T10 drop-off check)
  pos = nil,            -- simulated feet position, teleport fallback only
  vel = nil,            -- last velocity applied { x, y, z }
  teleportMode = false, -- true when SetLinearVelocity is off or failed this run
  endReason = nil,      -- set by endWallRun right before leaving WALLRUNNING
  endCarry = nil,
  jumpQueued = false,   -- jump pressed since the last onUpdate tick
  airborneLatchTime = 0.0,  -- seconds left to keep retrying the head-on latch probe (C2WS-T27)
  lastEntry = "(none yet)",
  lastEnd = "(none yet)",
  count = 0,
}

-- ---------------------------------------------------------------------------------------------
-- Wall-run (C2WS-T9)
--
-- Entered two ways, neither gated on any equipment: automatically from a glancing swing impact
-- (WallImpact.CheckWallCollisionDuringSwing), or manually by pressing jump with a wall close to V's
-- left or right (TryManualWallRun). While WALLRUNNING, UpdateWallHangPhysics re-applies the run
-- velocity every tick: along the wall at a fixed speed, a small sticky push into the wall, and Z
-- pinned to AntiGravityZ. See docs/DESIGN.md.
-- ---------------------------------------------------------------------------------------------

-- Probes from V's chest into the wall (along -normal). Returns the flat wall normal and hit point,
-- or nil if the wall is gone or what was hit is not a wall.
local function probeRunWall(pos, normal, distance)
  local cfg = WebSlinger.wallrun
  local origin = vec4(pos.x, pos.y, pos.z + cfg.probeHeight)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin,
    Vector4.new(-normal.x, -normal.y, 0.0, 0.0), distance)
  if not hit then return nil end
  local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
  if n2 < cfg.minWallNormal2D then return nil end
  return Vector4.new(hitNormal.x / n2, hitNormal.y / n2, 0.0, 0.0), hitPos
end

-- The run velocity for the current wall: wallParallelDir * speed + wallNormal * -StickyForce,
-- with Z pinned to AntiGravityZ.
local function runVelocity(r, cfg)
  return {
    x = r.dir.x * r.speed - r.normal.x * cfg.StickyForce,
    y = r.dir.y * r.speed - r.normal.y * cfg.StickyForce,
    z = cfg.AntiGravityZ,
  }
end

-- Applies velocity v to V for this tick. Uses SetLinearVelocity when enabled and available;
-- otherwise integrates r.pos and teleports, holding V WallStandoff off the wall plane (the
-- teleport path's stand-in for the sticky force).
local function applyRunVelocity(player, r, v, dt, hitPos)
  local cfg = WebSlinger.wallrun
  r.vel = v
  if not r.teleportMode then
    if cfg.UseLocomotionVelocity and setLinearVelocity(player, v) then return end
    r.teleportMode = true
    local p = player:GetWorldPosition()
    r.pos = vec4(p.x, p.y, p.z)
    print("[WebSlinger] wall-run: SetLinearVelocity unavailable or off, driving V by teleport")
  end
  local p = r.pos
  local nx, ny, nz = p.x + v.x * dt, p.y + v.y * dt, p.z + v.z * dt
  if hitPos ~= nil then
    local d = (nx - hitPos.x) * r.normal.x + (ny - hitPos.y) * r.normal.y
    nx = nx + r.normal.x * (cfg.WallStandoff - d)
    ny = ny + r.normal.y * (cfg.WallStandoff - d)
  end
  r.pos = vec4(nx, ny, nz)
  placeV(player, r.pos)
  -- Deliberately no swing.lastPos write here (C2WS-T12): trackVelocity runs every WALLRUNNING tick
  -- before this, and pre-setting lastPos to the new position made it measure ~0 m/s, so a
  -- teleport-driven run always tripped the "too slow" drop-off right after SpeedCheckGrace.
end

--- Ends the wall-run (state -> NONE). carry = true hands V's run velocity to the web-sling
-- momentum carry when the run was teleport-driven (with SetLinearVelocity the engine keeps it).
local function endWallRun(reason, carry)
  local r = WebSlinger.run
  r.endReason, r.endCarry = reason, carry
  WebSlinger.SetState(States.NONE)
end

--- Hands V to the wall-run: computes the wall-parallel direction (the perpendicular of the wall
-- normal whose sign matches V's travel), the run speed max(|currentVelocity|, MinWallRunSpeed),
-- enters WALLRUNNING and applies the first tick of run velocity. The MinWallRunSpeed floor
-- applies only when manual is true (jump trigger); a swing-impact entry keeps its actual speed. Accepts either a Vector4 or a
-- { x, y, z } table for currentVelocity. No equipment check gates entry. Returns true if the run
-- started.
function WallRun.InitiateWallRun(wallNormal, currentVelocity, hitPos, manual)
  local w, r, cfg = WebSlinger.wall, WebSlinger.run, WebSlinger.wallrun
  local n = flatUnit(wallNormal)
  if n == nil then return false end
  local vel = currentVelocity or { x = 0.0, y = 0.0, z = 0.0 }
  w.normal, w.hitPos, w.velocity = n, hitPos, { x = vel.x, y = vel.y, z = vel.z }

  local player = Game.GetPlayer()
  local wallParallelDir = Vector4.new(-n.y, n.x, 0.0, 0.0)
  local along = vel.x * wallParallelDir.x + vel.y * wallParallelDir.y
  if math.abs(along) < 1.0 and player ~= nil then
    -- Barely moving along the wall (e.g. a standing manual trigger): run where V is looking.
    local hx, hy = WebSlinger.AimHeading(player, false)
    along = hx * wallParallelDir.x + hy * wallParallelDir.y
  end
  if along < 0 then
    wallParallelDir = Vector4.new(n.y, -n.x, 0.0, 0.0)
  end

  r.normal, r.dir = n, wallParallelDir
  -- Lateral (2D) speed only: UpdateWallHangPhysics's ongoing check compares against
  -- measuredSpeed, which is horizontal-only, so entry speed must use the same measure or a
  -- fall with real vertical speed but little horizontal speed would qualify here and then
  -- immediately read as "too slow" once the grace period ends.
  local entrySpeed = math.sqrt(vel.x * vel.x + vel.y * vel.y)
  if manual then
    -- Manual trigger: no swing speed to preserve, so give the run its minimum speed.
    r.speed = math.max(entrySpeed, cfg.MinWallRunSpeed)
  else
    -- Swing impact: keep V's actual speed (momentum conservation). C2WS-T7 already requires
    -- impact.MinimumWallRunSpeed to route here, so no boost up to MinWallRunSpeed.
    r.speed = entrySpeed
  end
  -- The wall lies along -n from V; her right-hand side when facing the run direction is (dir.y, -dir.x).
  r.side = (-n.x * wallParallelDir.y + n.y * wallParallelDir.x) > 0 and 1 or -1
  r.time = 0.0  -- starts the WallRunMaxDuration timer (C2WS-T10)
  r.measuredSpeed = r.speed
  r.teleportMode = not cfg.UseLocomotionVelocity
  if player ~= nil then
    local p = player:GetWorldPosition()
    r.pos = vec4(p.x, p.y, p.z)
  end
  r.count = r.count + 1
  r.lastEntry = string.format("#%d  speed %.1f m/s  wall on %s", r.count, r.speed, r.side > 0 and "right" or "left")
  print("[WebSlinger] wall-run " .. r.lastEntry)

  WebSlinger.SetState(States.WALLRUNNING)
  if player ~= nil and WebSlinger.state == States.WALLRUNNING then
    applyRunVelocity(player, r, runVelocity(r, cfg), 0.0, hitPos)
  end
  return true
end

--- One wall-run tick (onUpdate, while WALLRUNNING): re-probes the wall, follows its normal round
-- gentle curves, and re-applies the run velocity so V can't slip off mid-run. Ends the run when
-- the wall runs out, something blocks the way ahead, WallRunMaxDuration passes, or V's speed drops
-- below impact.MinimumWallRunSpeed (C2WS-T10).
function WallRun.UpdateWallHangPhysics(deltaTime)
  local r, cfg = WebSlinger.run, WebSlinger.wallrun
  local player = Game.GetPlayer()
  if player == nil or r.normal == nil or r.dir == nil then
    endWallRun(player == nil and "no player" or "no wall (entered without InitiateWallRun)", false)
    return
  end

  -- Duration drop-off: no input needed, V just falls once the timer elapses.
  r.time = r.time + deltaTime
  if r.time >= cfg.WallRunMaxDuration then
    endWallRun("duration elapsed", true)
    return
  end

  -- Speed drop-off: holding back sheds run speed; the check also uses V's measured speed (from
  -- position deltas, after a short grace so the smoothed estimate can catch up with the entry
  -- speed), so a run stalled by geometry or a velocity write the engine ignores ends too.
  if Input.moveY <= -cfg.BrakeInputThreshold then
    r.speed = math.max(0.0, r.speed - cfg.BrakeDecel * deltaTime)
  end
  local speed = r.speed
  if r.time >= cfg.SpeedCheckGrace then
    local e = WebSlinger.swing.estVel
    r.measuredSpeed = math.sqrt(e.x * e.x + e.y * e.y)
    speed = math.min(speed, r.measuredSpeed)
  else
    r.measuredSpeed = speed
  end
  if speed < WebSlinger.impact.MinimumWallRunSpeed then
    endWallRun(string.format("too slow (%.1f m/s)", speed), true)
    return
  end

  local pos = r.teleportMode and r.pos or player:GetWorldPosition()
  local newNormal, hitPos = probeRunWall(pos, r.normal, cfg.WallProbeDistance)
  if newNormal == nil then
    endWallRun("ran off the wall", true)
    return
  end
  r.normal = newNormal
  local dir = Vector4.new(-newNormal.y, newNormal.x, 0.0, 0.0)
  if dir.x * r.dir.x + dir.y * r.dir.y < 0 then dir = Vector4.new(newNormal.y, -newNormal.x, 0.0, 0.0) end
  r.dir = dir

  local origin = vec4(pos.x, pos.y, pos.z + cfg.probeHeight)
  local blocked, _, blockNormal = WebSlinger.ExecuteSmartRaycast(origin, dir, cfg.BlockedProbeDistance)
  if blocked and (blockNormal.x * dir.x + blockNormal.y * dir.y) < -0.5 then
    endWallRun("blocked ahead", false)
    return
  end

  applyRunVelocity(player, r, runVelocity(r, cfg), deltaTime, hitPos)
end

--- Manual, Titanfall-style entry: called when jump is pressed. If V is not already in a traversal
-- state and a wall lies within ManualTriggerDistance to her left or right (side and forward-
-- diagonal probes; a wall straight ahead does not count), starts a wall-run on the nearest one.
-- Returns true if a run started.
function WallRun.TryManualWallRun()
  if WebSlinger.state ~= States.NONE then
    print(string.format("[WebSlinger] wall-run: manual probe skipped (state=%s, not NONE)", WebSlinger.state))
    return false
  end
  local player = Game.GetPlayer()
  if player == nil then
    print("[WebSlinger] wall-run: manual probe skipped (no player)")
    return false
  end
  local cfg, s = WebSlinger.wallrun, WebSlinger.swing

  local pos = player:GetWorldPosition()
  local origin = vec4(pos.x, pos.y, pos.z + cfg.probeHeight)
  local hx, hy = WebSlinger.AimHeading(player, true)
  local rx, ry = hy, -hx  -- V's right
  local probes = {
    Vector4.new(rx, ry, 0.0, 0.0),
    Vector4.new(-rx, -ry, 0.0, 0.0),
    Vector4.new(rx + hx, ry + hy, 0.0, 0.0),
    Vector4.new(-rx + hx, -ry + hy, 0.0, 0.0),
  }

  -- A wall the swing-impact check would call head-on (above WallLatchAngleThreshold) is left to
  -- TryManualWallLatch, so the side/head-on split matches CheckWallCollisionDuringSwing (C2WS-T21).
  local maxFacing = math.min(cfg.ManualMaxFacingDot, WebSlinger.impact.WallLatchAngleThreshold)
  local bestNormal, bestPos, bestDist = nil, nil, math.huge
  local bestDot, sawAnyHit = nil, false
  for i, dir in ipairs(probes) do
    local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin, dir, cfg.ManualTriggerDistance)
    if hit then
      sawAnyHit = true
      local n = flatUnit(hitNormal)
      local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
      local dot = n ~= nil and math.abs(n.x * hx + n.y * hy) or nil
      -- C2WS-T27 diagnostic (always on; only runs on a jump press, so it never spams the log):
      -- ExecuteSmartRaycast normalizes `dir` internally (see its own definition), so the diagonal
      -- probes' non-unit-length Vector4s above do NOT extend or shrink the actual raycast distance
      -- -- this print confirms that per probe in the field rather than leaving it assumed.
      print(string.format(
        "[WebSlinger] wall-run: probe #%d hit, n2=%.2f dot=%s (maxFacing=%.2f, minWallNormal2D=%.2f)",
        i, n2, dot ~= nil and string.format("%.2f", dot) or "nil", maxFacing, cfg.minWallNormal2D))
      if n ~= nil and n2 >= cfg.minWallNormal2D and dot <= maxFacing then
        local dx, dy = hitPos.x - origin.x, hitPos.y - origin.y
        local dist = dx * dx + dy * dy
        if dist < bestDist then bestNormal, bestPos, bestDist, bestDot = n, hitPos, dist, dot end
      end
    end
  end
  if bestNormal == nil then
    print(string.format("[WebSlinger] wall-run: manual probe found no qualifying side wall (sawAnyHit=%s)",
      tostring(sawAnyHit)))
    return false
  end

  local seed = s.carry and s.vel or s.estVel
  local velocity = { x = seed.x, y = seed.y, z = seed.z }
  s.carry = false
  print("[WebSlinger] wall-run: manual trigger (jump)")
  return WebSlinger.InitiateWallRun(bestNormal, velocity, bestPos, true)
end

--- Manual head-on entry into CLIMBING (C2WS-T21): called when jump is pressed in NONE after
-- TryManualWallRun found no side wall. Probes straight ahead along V's look/move heading out to
-- ManualLatchDistance; a wall facing her head-on (|heading . normal| above the swing-impact
-- check's WallLatchAngleThreshold, the complement of TryManualWallRun's side filter) latches her
-- onto it immediately. No swing, no minimum approach speed (standing, walking, running or
-- falling all qualify: the press is the deliberate action), and no equipment check.
-- Returns true if V latched.
function WallRun.TryManualWallLatch()
  if WebSlinger.state ~= States.NONE then
    print(string.format("[WebSlinger] wall-latch: manual probe skipped (state=%s, not NONE)", WebSlinger.state))
    return false
  end
  local player = Game.GetPlayer()
  if player == nil then
    print("[WebSlinger] wall-latch: manual probe skipped (no player)")
    return false
  end
  local cfg, s = WebSlinger.wallrun, WebSlinger.swing

  local pos = player:GetWorldPosition()
  local origin = vec4(pos.x, pos.y, pos.z + cfg.probeHeight)
  local hx, hy = WebSlinger.AimHeading(player, true)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(
    origin, Vector4.new(hx, hy, 0.0, 0.0), cfg.ManualLatchDistance)
  -- C2WS-T27 diagnostic (always on; only runs on a jump press that TryManualWallRun already
  -- declined, so it never spams the log): names exactly which guard rejected the probe and with
  -- what value, so a live repro's CET console log pinpoints the failing check.
  if not hit then
    print(string.format("[WebSlinger] wall-latch: no hit within ManualLatchDistance (%.2f m, heading %.2f,%.2f)",
      cfg.ManualLatchDistance, hx, hy))
    return false
  end

  local n = flatUnit(hitNormal)
  local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
  if n == nil or n2 < cfg.minWallNormal2D then  -- floor/ledge, not a wall
    print(string.format("[WebSlinger] wall-latch: hit rejected, not a wall (n2=%.2f, minWallNormal2D=%.2f)",
      n2, cfg.minWallNormal2D))
    return false
  end
  local facing = math.abs(n.x * hx + n.y * hy)
  if facing <= WebSlinger.impact.WallLatchAngleThreshold then
    print(string.format("[WebSlinger] wall-latch: hit too glancing (facing=%.2f, need > %.2f)",
      facing, WebSlinger.impact.WallLatchAngleThreshold))
    return false
  end

  local seed = s.carry and s.vel or s.estVel
  local velocity = { x = seed.x, y = seed.y, z = seed.z }
  s.carry = false
  print(string.format("[WebSlinger] wall-latch: manual trigger (jump, facing %.2f)", facing))
  WebSlinger.TriggerWallLatch(n, hitPos, velocity)
  return true
end

-- Camera tilt plays on entry (rolled away from the wall) and blends back to neutral on exit.
local function onEnterWallRunning()
  local r, cfg = WebSlinger.run, WebSlinger.wallrun
  r.endReason, r.endCarry = nil, nil
  if r.normal ~= nil then
    WebSlinger.SetCameraTilt(cfg.CameraTiltDeg * r.side, cfg.CameraTiltTime)
  end
end

local function onExitWallRunning()
  local r, s = WebSlinger.run, WebSlinger.swing
  WebSlinger.SetCameraTilt(0.0, WebSlinger.wallrun.CameraTiltTime)
  local reason = r.endReason or "left WALLRUNNING via SetState"
  if r.endCarry and r.teleportMode and r.pos ~= nil and r.vel ~= nil then
    -- Teleport-driven run: keep its speed going through the web-sling momentum carry.
    s.pos = vec4(r.pos.x, r.pos.y, r.pos.z)
    s.vel = { x = r.vel.x, y = r.vel.y, z = r.vel.z }
    s.carry, s.carryTime = true, 0.0
  end
  r.lastEnd = string.format("%s after %.2f s", reason, r.time)
  print("[WebSlinger] wall-run ended: " .. r.lastEnd)
  r.normal, r.dir, r.pos, r.endReason, r.endCarry = nil, nil, nil, nil, nil
end

--- The wall-run's section of the settings window: the live run, the last entry and end, tunables.
function WallRun.DrawOverlay()
  local r, wr = WebSlinger.run, WebSlinger.wallrun
  ImGui.Text("Wall-run: press jump with a wall to your left/right, or glance off one mid-swing")
  if WebSlinger.state == States.WALLRUNNING and r.vel ~= nil then
    ImGui.Text(string.format("Running: %.2f s   Remaining: %.2f s   Mode: %s", r.time,
      math.max(0.0, wr.WallRunMaxDuration - r.time), r.teleportMode and "teleport" or "SetLinearVelocity"))
    ImGui.Text(string.format("Speed %.1f m/s (measured %.1f, drop-off below %.1f)", r.speed,
      r.measuredSpeed, WebSlinger.impact.MinimumWallRunSpeed))
  end
  ImGui.Text("Last wall-run: " .. tostring(r.lastEntry))
  ImGui.Text("Last wall-run end: " .. tostring(r.lastEnd))
  wr.UseLocomotionVelocity = ImGui.Checkbox("Wall-run via SetLinearVelocity", wr.UseLocomotionVelocity)
  wr.MinWallRunSpeed = ImGui.SliderFloat("Wall-run min speed", wr.MinWallRunSpeed, 5.0, 30.0)
  wr.StickyForce = ImGui.SliderFloat("Wall-run sticky force", wr.StickyForce, 0.0, 5.0)
  wr.AntiGravityZ = ImGui.SliderFloat("Wall-run anti-gravity Z", wr.AntiGravityZ, -2.0, 6.0)
  wr.CameraTiltDeg = ImGui.SliderFloat("Wall-run camera tilt", wr.CameraTiltDeg, 0.0, 25.0)
  wr.WallRunMaxDuration = ImGui.SliderFloat("Wall-run max duration", wr.WallRunMaxDuration, 0.5, 10.0)
  wr.BrakeDecel = ImGui.SliderFloat("Wall-run brake decel", wr.BrakeDecel, 0.0, 40.0)
  wr.ManualTriggerDistance = ImGui.SliderFloat("Wall-run jump reach", wr.ManualTriggerDistance, 0.5, 4.0)
  wr.ManualLatchDistance = ImGui.SliderFloat("Wall-latch jump reach", wr.ManualLatchDistance, 0.5, 2.0)
  wr.AirborneLatchWindow = ImGui.SliderFloat("Wall-latch airborne retry window", wr.AirborneLatchWindow, 0.0, 2.0)
  wr.CameraTiltTime = ImGui.SliderFloat("Wall-run tilt ease time", wr.CameraTiltTime, 0.0, 1.0)
end

--- Puts the wall-run tunables, live state and functions on the mod object, sets WALLRUNNING's
-- hooks, and keeps the input table for the brake axis.
function WallRun.Install(mod, input)
  WebSlinger = mod
  Input = input
  for key, value in pairs(fields) do mod[key] = value end
  mod.EndWallRun = endWallRun
  mod.InitiateWallRun = WallRun.InitiateWallRun
  mod.UpdateWallHangPhysics = WallRun.UpdateWallHangPhysics
  mod.TryManualWallRun = WallRun.TryManualWallRun
  mod.TryManualWallLatch = WallRun.TryManualWallLatch
  mod.StateHooks[States.WALLRUNNING].onEnter = onEnterWallRunning
  mod.StateHooks[States.WALLRUNNING].onExit = onExitWallRunning
end

return WallRun

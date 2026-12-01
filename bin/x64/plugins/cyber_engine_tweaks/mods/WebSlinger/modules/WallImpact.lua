-- WallImpact: the wall-impact angle check during a swing (C2WS-T7), moved out of init.lua by
-- C2WS-T84. A head-on hit latches (CLIMBING), a glancing one at speed wall-runs, a glancing one too
-- slow to run latches. Install(mod) puts the impact tunables, the wall hand-off record and
-- CheckWallCollisionDuringSwing on the mod object.

local VecMath = require("modules/VecMath")
local vec4 = VecMath.vec4

local WallImpact = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by WallImpact.Install

-- The impact tunables and the hand-off to the climb / wall-run. Install puts each on the mod object.
local fields = {
  -- Wall-impact check during a swing (C2WS-T7) tunables.
  impact = {
    WallCheckDistance = 2.0,         -- metres ahead of V's velocity the impact probe reaches
    WallLatchAngleThreshold = 0.75,  -- |movementDir . wallNormal2D| above this = head-on -> latch
    MinimumWallRunSpeed = 8.0,       -- m/s; a diagonal hit slower than this latches instead
    probeHeight = 1.2,               -- metres above V's feet the impact probe starts
    minMoveSpeed2D = 1.0,            -- below this horizontal speed there is no travel direction to test
    minWallNormal2D = 0.5,           -- hit normals flatter than this (floors, ledges) are not walls
  },

  -- Hand-off from the impact check to the climb / wall-run mechanics (C2WS-T8 / C2WS-T9).
  -- Written by TriggerWallLatch / InitiateWallRun right before they enter their state.
  wall = {
    normal = nil,     -- Vector4 flat (z = 0) unit wall normal, pointing out of the wall
    hitPos = nil,     -- Vector4 impact point
    velocity = nil,   -- { x, y, z } V's velocity at impact
    lastImpact = "(none yet)",  -- one-line log of the last impact decision, for the panel
    impactCount = 0,
  },
}

-- ---------------------------------------------------------------------------------------------
-- Wall-impact angle check during a swing (C2WS-T7)
--
-- Each tick while IsGrappling, a flat probe runs ahead of V's swing velocity. If it touches a
-- wall, the angle between her horizontal travel direction and the wall's flat normal decides the
-- follow-up: head-on latches (Mantis Blade climb), a glancing hit at speed wall-runs, and a
-- glancing hit too slow to run falls back to latching. The rope is always released first, so the
-- transition log reads SLINGING -> NONE -> (CLIMBING|WALLRUNNING).
-- ---------------------------------------------------------------------------------------------

--- Runs the impact probe ahead of V's swing velocity. Returns true if it hit a wall and handed V
-- to the latch or wall-run state (the caller must then skip this tick's swing physics).
function WallImpact.CheckWallCollisionDuringSwing()
  if not WebSlinger.IsGrappling then return false end
  local s, cfg = WebSlinger.swing, WebSlinger.impact
  local v = s.vel
  if s.pos == nil or v == nil then return false end

  local speed2D = math.sqrt(v.x * v.x + v.y * v.y)
  if speed2D < cfg.minMoveSpeed2D then return false end
  local movementDir = Vector4.new(v.x / speed2D, v.y / speed2D, 0.0, 0.0)

  local origin = vec4(s.pos.x, s.pos.y, s.pos.z + cfg.probeHeight)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin, movementDir, cfg.WallCheckDistance)
  if not hit then return false end

  local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
  if n2 < cfg.minWallNormal2D then return false end  -- floor/ceiling-ish surface, not a wall
  local wallNormal2D = Vector4.new(hitNormal.x / n2, hitNormal.y / n2, 0.0, 0.0)

  local impactAngle = movementDir.x * wallNormal2D.x + movementDir.y * wallNormal2D.y
  -- Lateral (2D) speed, matching the documented "minimum lateral speed" trigger and the
  -- horizontal-only measuredSpeed check wall-run uses once it's running (C2WS-T9/T10): a 3D
  -- magnitude here let a steep vertical fall alone satisfy the threshold, then immediately
  -- fail the horizontal-only ongoing check a fraction of a second into the run.
  local currentSpeed = speed2D
  local velocity = { x = v.x, y = v.y, z = v.z }

  local branch
  if math.abs(impactAngle) > cfg.WallLatchAngleThreshold then
    branch = "latch (head-on)"
  elseif currentSpeed >= cfg.MinimumWallRunSpeed then
    branch = "wall-run"
  else
    branch = "latch (slow fallback)"
  end

  local w = WebSlinger.wall
  w.impactCount = w.impactCount + 1
  w.lastImpact = string.format("angle %.2f  speed %.1f m/s -> %s", impactAngle, currentSpeed, branch)
  print(string.format("[WebSlinger] wall impact #%d: %s", w.impactCount, w.lastImpact))

  WebSlinger.StopGrapple("wall impact")
  if branch == "wall-run" then
    WebSlinger.InitiateWallRun(wallNormal2D, velocity, hitPos)
  else
    WebSlinger.TriggerWallLatch(wallNormal2D, hitPos, velocity)
  end
  return true
end

--- The impact check's section of the settings window: its last decision and tunables.
function WallImpact.DrawOverlay()
  ImGui.Text("Last wall impact: " .. tostring(WebSlinger.wall.lastImpact))
  local ic = WebSlinger.impact
  ic.WallCheckDistance = ImGui.SliderFloat("Wall check distance", ic.WallCheckDistance, 0.5, 6.0)
  ic.WallLatchAngleThreshold = ImGui.SliderFloat("Latch angle threshold", ic.WallLatchAngleThreshold, 0.0, 1.0)
  ic.MinimumWallRunSpeed = ImGui.SliderFloat("Min wall-run speed", ic.MinimumWallRunSpeed, 0.0, 25.0)
end

--- Puts the impact tunables, the wall hand-off record and CheckWallCollisionDuringSwing on the mod object.
function WallImpact.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
  mod.CheckWallCollisionDuringSwing = WallImpact.CheckWallCollisionDuringSwing
end

return WallImpact

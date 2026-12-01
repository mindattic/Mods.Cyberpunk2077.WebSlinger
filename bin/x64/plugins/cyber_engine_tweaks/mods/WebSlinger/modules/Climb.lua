-- Climb: the Mantis Blade wall-latch and climb (C2WS-T8), moved out of init.lua by C2WS-T84.
-- TriggerWallLatch is how every mechanic hands V to it. Install(mod, input) puts the climb tunables,
-- the live climbing state, TriggerWallLatch, UpdateClimb and ExitClimb on the mod object, sets
-- CLIMBING's hooks, and takes modules/Input.lua's table for the move axes.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local Raycast = require("modules/Raycast")
local States = require("modules/StateMachine").States
local vec4 = VecMath.vec4
local isGrounded = Raycast.IsGrounded
local placeV = PlayerGlue.Teleport

local Climb = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by Climb.Install
local Input = nil      -- modules/Input.lua's table (move axes), handed over by Climb.Install

-- The climb tunables and live state. Install puts each on the mod object.
local fields = {
  -- Wall-climb (C2WS-T8) tunables. Distances in metres, speeds in m/s.
  climb = {
    speedUp = 3.0,          -- climbing up the wall
    speedDown = 4.0,        -- climbing down the wall
    speedStrafe = 3.0,      -- sideways along the wall
    standoff = 0.45,        -- V's feet are held this far out from the wall surface
    probeHeight = 1.2,      -- the stick probe starts this far above V's feet (chest)
    stickDistance = 1.0,    -- probe reaches standoff + this into the wall; a miss means an edge
    minWallNormal2D = 0.5,  -- surfaces flatter than this (ledges, slopes) are not climbable walls
    -- (jump off the wall: see WebSlinger.walljump, C2WS-T11)
    mantleForward = 0.8,    -- top edge: how far over the ledge V is placed
    mantleReach = 2.5,      -- top edge: how far down from above the ledge the landing probe looks
  },

  -- Live wall-climb state. Written by the onUpdate tick, the CLIMBING hooks and the input observer.
  climbing = {
    pos = nil,          -- Vector4 V's feet position while climbing
    normal = nil,       -- Vector4 flat unit wall normal, pointing out of the wall
    jumpQueued = false, -- Jump pressed while CLIMBING; consumed by the next climb tick
    startZ = 0.0,       -- feet height on entering CLIMBING, for the "climbed" readout
    invulnerable = false,  -- true while WebSlinger holds the god-mode flag (see docs/DESIGN.md)
    lastExit = "(none yet)",
  },
}

--- Hands V to the wall-climb mechanic (C2WS-T8): records the wall, enters CLIMBING.
-- No equipment check of any kind: the climb is a permanent ability the mod grants, so this never
-- queries Mantis Blades, Monowire, or any other cyberware slot.
function Climb.TriggerWallLatch(wallNormal2D, hitPos, velocity)
  local w = WebSlinger.wall
  w.normal, w.hitPos, w.velocity = wallNormal2D, hitPos, velocity
  WebSlinger.SetState(States.CLIMBING)
end

-- ---------------------------------------------------------------------------------------------
-- Wall-climb (C2WS-T8), flavoured as a Mantis Blade climb.
--
-- A built-in ability of the mod: nothing here (or in TriggerWallLatch) ever checks V's equipped
-- cyberware. While CLIMBING, V's feet position is owned by this tick and written back with the
-- teleportation facility (the same mechanism the web-sling uses), which is what suspends native
-- gravity; fall damage is suppressed with a WebSlinger-owned god-mode flag for exactly the time
-- spent in CLIMBING. Directional input moves V in the wall's plane; a probe into the wall at the
-- new position decides whether there is still wall there (an edge exits to NONE instead of letting
-- V move past it). Jump is a wall-jump (C2WS-T11): outward + upward impulse handed to the momentum carry.
-- ---------------------------------------------------------------------------------------------

local CLIMB_GODMODE_REASON = "WebSlinger.Climb"

-- Toggles the fall-damage suppression flag. Invulnerable god mode is added under WebSlinger's own
-- reason name, so removing it never touches god mode from any other source (debug menus, quests).
local function setClimbInvulnerable(player, on)
  local c = WebSlinger.climbing
  if on == c.invulnerable then return end
  local ok = PlayerGlue.SetInvulnerable(player, on, CLIMB_GODMODE_REASON)
  if ok then
    c.invulnerable = on
  else
    -- Leave c.invulnerable unchanged on failure: claiming success here would make the guard
    -- above short-circuit every later retry, stranding the engine's god-mode flag on forever.
    print("[WebSlinger] climb: god-mode toggle failed (" .. (on and "add" or "remove") .. ")")
  end
end

-- Flattens a surface normal to a unit wall normal (z = 0), or nil if the surface is not wall-like.
local function wallNormalFrom(hitNormal)
  local n2 = math.sqrt(hitNormal.x * hitNormal.x + hitNormal.y * hitNormal.y)
  if n2 < WebSlinger.climb.minWallNormal2D then return nil end
  return Vector4.new(hitNormal.x / n2, hitNormal.y / n2, 0.0, 0.0)
end

-- Probes into the wall (along -normal) from chest height above feet position p. Returns the hit
-- point and the refreshed flat wall normal, or nil, nil when there is no wall there (an edge).
local function probeWall(p, normal)
  local cfg = WebSlinger.climb
  local origin = vec4(p.x, p.y, p.z + cfg.probeHeight)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin,
    Vector4.new(-normal.x, -normal.y, 0.0, 0.0), cfg.standoff + cfg.stickDistance)
  if not hit then return nil, nil end
  local n = wallNormalFrom(hitNormal)
  if n == nil then return nil, nil end
  return hitPos, n
end

-- Leaves CLIMBING. vel (optional) is handed to the web-sling momentum carry so a climb-jump flies
-- an arc under the mod's gravity; without it, native physics takes V from where she is.
local function exitClimb(reason, vel)
  local c, s = WebSlinger.climbing, WebSlinger.swing
  c.lastExit = reason
  print("[WebSlinger] climb exit: " .. reason)
  WebSlinger.SetState(States.NONE)
  if vel ~= nil and c.pos ~= nil then
    s.pos = vec4(c.pos.x, c.pos.y, c.pos.z)
    s.vel = { x = vel.x, y = vel.y, z = vel.z }
    s.estVel = { x = vel.x, y = vel.y, z = vel.z }
    s.carry, s.carryTime = true, 0.0
  end
end

-- Top edge: try to put V on top of the ledge she just climbed past. Returns true if placed.
local function tryMantle(player, c)
  local cfg = WebSlinger.climb
  local n = c.normal
  local over = vec4(c.pos.x - n.x * (cfg.standoff + cfg.mantleForward),
    c.pos.y - n.y * (cfg.standoff + cfg.mantleForward),
    c.pos.z + cfg.probeHeight + 1.0)
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(over, Vector4.new(0.0, 0.0, -1.0, 0.0), cfg.mantleReach)
  if not hit or hitNormal.z < 0.6 then return false end
  c.pos = vec4(hitPos.x, hitPos.y, hitPos.z)
  placeV(player, c.pos)
  return true
end

local function onEnterClimbing()
  local c, s, cfg = WebSlinger.climbing, WebSlinger.swing, WebSlinger.climb
  local player = Game.GetPlayer()
  if player == nil then
    c.lastExit = "no player on enter"
    WebSlinger.SetState(States.NONE)
    return
  end

  local pos = player:GetWorldPosition()
  -- Every entry comes through TriggerWallLatch, which records the wall it hit.
  local normal = WebSlinger.wall.normal

  local hitPos, n = nil, nil
  if normal ~= nil then
    -- Allow a slightly longer reach on entry: the impact probe may have fired up to 2 m out.
    local origin = vec4(pos.x, pos.y, pos.z + cfg.probeHeight)
    local hit, hp, hn = WebSlinger.ExecuteSmartRaycast(origin, Vector4.new(-normal.x, -normal.y, 0.0, 0.0),
      WebSlinger.impact.WallCheckDistance + cfg.standoff + cfg.stickDistance)
    if hit then hitPos, n = hp, wallNormalFrom(hn) end
  end
  if hitPos == nil or n == nil then
    c.lastExit = "no climbable wall on enter"
    WebSlinger.SetState(States.NONE)
    return
  end

  c.normal = n
  c.pos = vec4(hitPos.x + n.x * cfg.standoff, hitPos.y + n.y * cfg.standoff, pos.z)
  c.startZ = pos.z
  c.jumpQueued = false
  -- Zero residual velocity into the wall: nothing carries over from the swing or the fall.
  s.carry, s.carryTime = false, 0.0
  s.vel = { x = 0.0, y = 0.0, z = 0.0 }
  s.estVel = { x = 0.0, y = 0.0, z = 0.0 }
  WebSlinger.wall.velocity = { x = 0.0, y = 0.0, z = 0.0 }
  setClimbInvulnerable(player, true)
  placeV(player, c.pos)
  WebSlinger.PlayImpactFeedback(1.0, "wall-latch impact")  -- C2WS-T13
end

local function onExitClimbing()
  local c = WebSlinger.climbing
  c.jumpQueued = false
  local player = Game.GetPlayer()
  if player ~= nil then
    setClimbInvulnerable(player, false)
  else
    -- No player reference to call RemoveGodMode on: leave c.invulnerable as it was (true) so a
    -- later successful setClimbInvulnerable(player, false) still runs instead of being skipped
    -- by the already-off guard, which would otherwise strand the engine's flag on forever.
    print("[WebSlinger] climb: god-mode toggle skipped on exit (no player reference)")
  end
end

--- One wall-climb tick while CLIMBING: wall-jump, then directional movement in the wall plane
-- with edge detection, then writes V's position. onUpdate only.
function Climb.UpdateClimb(dt)
  if WebSlinger.state ~= States.CLIMBING then return end
  local c, cfg = WebSlinger.climbing, WebSlinger.climb
  local player = Game.GetPlayer()
  if player == nil or c.pos == nil or c.normal == nil then
    exitClimb("lost player or wall", nil)
    return
  end
  local n = c.normal

  if c.jumpQueued then
    c.jumpQueued = false
    -- A jump blocked by the wall-jump cooldown leaves V on the wall.
    if WebSlinger.WallJump() then return end
  end

  -- Wall-plane axes: up is world up; right is to V's right while she faces into the wall.
  local rx, ry = -n.y, n.x
  local my = Input.moveY
  local vertical = my * (my > 0 and cfg.speedUp or cfg.speedDown)
  local lateral = Input.moveX * cfg.speedStrafe

  if math.abs(vertical) > 1e-3 or math.abs(lateral) > 1e-3 then
    local target = vec4(c.pos.x + rx * lateral * dt, c.pos.y + ry * lateral * dt, c.pos.z + vertical * dt)

    -- Something solid in the way along the wall (overhang, adjacent wall): stay put this tick.
    local from = vec4(c.pos.x, c.pos.y, c.pos.z + cfg.probeHeight)
    local dx, dy, dz = target.x - c.pos.x, target.y - c.pos.y, target.z - c.pos.z
    local step = math.sqrt(dx * dx + dy * dy + dz * dz)
    local blocked = WebSlinger.ExecuteSmartRaycast(from, Vector4.new(dx, dy, dz, 0.0), step + 0.3)

    if not blocked then
      if vertical < 0.0 and isGrounded(target) then
        exitClimb("reached the ground", nil)
        return
      end
      local hitPos, newNormal = probeWall(target, n)
      if hitPos == nil then
        -- Past the wall's edge. Never move V there: over the top she mantles onto the ledge if
        -- there is one, otherwise (and at side/bottom edges) she lets go where she is.
        if vertical > 0.0 and tryMantle(player, c) then
          exitClimb("mantled over the top", nil)
        else
          exitClimb("reached the wall's edge", nil)
        end
        return
      end
      -- Follow the surface: refresh the normal and keep V at the standoff distance from it.
      c.normal = newNormal
      c.pos = vec4(hitPos.x + newNormal.x * cfg.standoff, hitPos.y + newNormal.y * cfg.standoff, target.z)
    end
  end

  placeV(player, c.pos)
  WebSlinger.swing.lastPos = vec4(c.pos.x, c.pos.y, c.pos.z)
end

--- Mod reload / game exit: a reloaded instance starts with fresh state and would never remove the
-- climb's god-mode flag, so this one removes it.
function Climb.Shutdown()
  local player = Game.GetPlayer()
  if player ~= nil and WebSlinger.climbing.invulnerable then setClimbInvulnerable(player, false) end
end

-- A CLIMBING exit with no player reference (load screen) could not remove the climb's god-mode
-- flag and left climbing.invulnerable set for a retry: retry it here once a player is back, so
-- V is not left invulnerable and the next climb's add is not skipped by the already-on guard.
function Climb.RetryGodModeRelease()
  if WebSlinger.climbing.invulnerable and WebSlinger.state ~= States.CLIMBING then
    local player = Game.GetPlayer()
    if player ~= nil then setClimbInvulnerable(player, false) end
  end
end

--- The climb's section of the settings window: where V is on the wall, the last exit, the speeds.
function Climb.DrawOverlay()
  local c, cc = WebSlinger.climbing, WebSlinger.climb
  if WebSlinger.state == States.CLIMBING and c.pos ~= nil then
    ImGui.Text(string.format("Climb: %.1f m above entry   Move (%.2f, %.2f)   No fall damage: %s",
      c.pos.z - c.startZ, Input.moveX, Input.moveY, tostring(c.invulnerable)))
  end
  ImGui.Text("Last climb exit: " .. tostring(c.lastExit))
  cc.speedUp = ImGui.SliderFloat("Climb speed up", cc.speedUp, 0.5, 10.0)
  cc.speedStrafe = ImGui.SliderFloat("Climb strafe speed", cc.speedStrafe, 0.5, 10.0)
end

Climb.Exit = exitClimb

--- Puts the climb tunables, live state, TriggerWallLatch, UpdateClimb and ExitClimb on the mod
-- object, sets CLIMBING's hooks, and keeps the input table for the move axes.
function Climb.Install(mod, input)
  WebSlinger = mod
  Input = input
  for key, value in pairs(fields) do mod[key] = value end
  mod.TriggerWallLatch = Climb.TriggerWallLatch
  mod.UpdateClimb = Climb.UpdateClimb
  mod.ExitClimb = exitClimb
  mod.StateHooks[States.CLIMBING].onEnter = onEnterClimbing
  mod.StateHooks[States.CLIMBING].onExit = onExitClimbing
end

return Climb

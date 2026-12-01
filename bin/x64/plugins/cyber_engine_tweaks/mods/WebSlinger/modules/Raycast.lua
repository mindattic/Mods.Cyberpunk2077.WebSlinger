-- Raycast: wall detection (C2WS-T4), moved out of init.lua by C2WS-T84. ExecuteSmartRaycast is the
-- raycast every mechanic builds on and IsGrounded its short probe straight down; the forward wall
-- probe with its opt-in debug overlay and the frame-time counters live here too. Install(mod) puts
-- ExecuteSmartRaycast, the debug switch, the probe and the timing on the mod object.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local WorldDraw = require("modules/WorldDraw")
local vec4, normalized, smooth = VecMath.vec4, VecMath.normalized, VecMath.smooth
local drawWorldLine, drawWorldPoint = WorldDraw.Line, WorldDraw.Point

local Raycast = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by Raycast.Install

-- The debug probe's switch and tunables, the latest probe and the frame-time counters. Install
-- puts each on the mod object.
local fields = {
  debugRaycast = false,  -- "Debug: show wall raycast" checkbox
  probeDistance = 3.0,   -- metres the forward wall probe reaches
  probeHeight = 1.2,     -- metres above V's feet the probe starts (roughly chest height)

  -- Latest probe, written once per onUpdate tick and only read by onDraw.
  probe = {
    valid = false,
    origin = nil,
    target = nil,
    hit = false,
    hitPos = nil,
    hitNormal = nil,
  },

  -- Frame-time counters for the debug panel (milliseconds).
  timing = {
    frameMs = 0.0,    -- smoothed onUpdate deltaTime
    raycastMs = 0.0,  -- smoothed cost of the raycast itself
  },
}

-- Collision groups the probe tests against. Walls are static geometry; terrain covers rock faces.
local WALL_COLLISION_GROUPS = { "Static", "Terrain" }

--- Casts a ray against world collision and reports the first wall surface it touches.
-- origin: Vector4 world position the ray starts from.
-- direction: Vector4 direction (need not be normalized).
-- maxDistance: number, metres.
-- Returns hit (bool), hitPos (Vector4 or nil), hitNormal (Vector4 or nil). hitNormal is unit
-- length and always faces back toward the ray origin (away from the wall surface).
function Raycast.ExecuteSmartRaycast(origin, direction, maxDistance)
  local dir = normalized(direction)
  if dir == nil or maxDistance == nil or maxDistance <= 0 then
    return false, nil, nil
  end

  local target = vec4(
    origin.x + dir.x * maxDistance,
    origin.y + dir.y * maxDistance,
    origin.z + dir.z * maxDistance)

  local queries = Game.GetSpatialQueriesSystem()
  if queries == nil then return false, nil, nil end

  local bestHit, bestDist = nil, math.huge
  for _, group in ipairs(WALL_COLLISION_GROUPS) do
    local ok, trace = queries:SyncRaycastByCollisionGroup(origin, target, group, false, false)
    if ok and trace ~= nil then
      local pos = trace.position
      local dx, dy, dz = pos.x - origin.x, pos.y - origin.y, pos.z - origin.z
      local dist = dx * dx + dy * dy + dz * dz
      if dist < bestDist then
        bestDist, bestHit = dist, trace
      end
    end
  end

  if bestHit == nil then return false, nil, nil end

  local hitPos = vec4(bestHit.position.x, bestHit.position.y, bestHit.position.z)
  local hitNormal = normalized(bestHit.normal)
  if hitNormal == nil then
    -- Degenerate normal from the engine: fall back to facing straight back along the ray.
    hitNormal = Vector4.new(-dir.x, -dir.y, -dir.z, 0.0)
  elseif hitNormal.x * dir.x + hitNormal.y * dir.y + hitNormal.z * dir.z > 0 then
    -- Back-face hit: flip so the normal always points out of the wall, toward the caster.
    hitNormal = Vector4.new(-hitNormal.x, -hitNormal.y, -hitNormal.z, 0.0)
  end

  return true, hitPos, hitNormal
end

-- Whether there is ground within 0.6 m below feet position pos.
local function isGrounded(pos)
  local hit = Raycast.ExecuteSmartRaycast(vec4(pos.x, pos.y, pos.z + 0.3), Vector4.new(0.0, 0.0, -1.0, 0.0), 0.6)
  return hit
end

-- Runs the forward wall probe from V's chest along her horizontal facing. Called once per
-- onUpdate tick, never from onDraw.
local function updateWallProbe()
  local probe = WebSlinger.probe
  local player = Game.GetPlayer()
  if player == nil then
    probe.valid = false
    return
  end

  local pos = player:GetWorldPosition()
  local fwd = PlayerGlue.Facing(player)
  local flat = normalized(Vector4.new(fwd.x, fwd.y, 0.0, 0.0)) or Vector4.new(0.0, 1.0, 0.0, 0.0)
  local origin = vec4(pos.x, pos.y, pos.z + WebSlinger.probeHeight)

  local started = os.clock()
  local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(origin, flat, WebSlinger.probeDistance)
  local elapsedMs = (os.clock() - started) * 1000.0
  WebSlinger.timing.raycastMs = smooth(WebSlinger.timing.raycastMs, elapsedMs)

  probe.valid = true
  probe.origin = origin
  probe.target = vec4(
    origin.x + flat.x * WebSlinger.probeDistance,
    origin.y + flat.y * WebSlinger.probeDistance,
    origin.z)
  probe.hit = hit
  probe.hitPos = hitPos
  probe.hitNormal = hitNormal
end

local function drawRaycastOverlay()
  local probe = WebSlinger.probe
  if not probe.valid then return end

  local drawList = ImGui.GetBackgroundDrawList()
  local green = ImGui.GetColorU32(0.2, 1.0, 0.2, 1.0)
  local red = ImGui.GetColorU32(1.0, 0.25, 0.25, 1.0)
  local yellow = ImGui.GetColorU32(1.0, 0.9, 0.1, 1.0)

  if probe.hit then
    drawWorldLine(drawList, probe.origin, probe.hitPos, green, 2.0)
    drawWorldPoint(drawList, probe.hitPos, green, 5.0)
    local n = probe.hitNormal
    local normalEnd = vec4(probe.hitPos.x + n.x * 0.5, probe.hitPos.y + n.y * 0.5, probe.hitPos.z + n.z * 0.5)
    drawWorldLine(drawList, probe.hitPos, normalEnd, yellow, 2.0)
  else
    drawWorldLine(drawList, probe.origin, probe.target, red, 2.0)
  end
end

--- The wall probe's section of the settings window: the debug switch, the probe readout and the
-- frame-time counters.
function Raycast.DrawOverlay()
  WebSlinger.debugRaycast = ImGui.Checkbox("Debug: show wall raycast", WebSlinger.debugRaycast)
  if WebSlinger.debugRaycast then
    local probe = WebSlinger.probe
    if probe.valid and probe.hit then
      local n = probe.hitNormal
      ImGui.Text(string.format("Wall: HIT  normal (%.2f, %.2f, %.2f)", n.x, n.y, n.z))
    elseif probe.valid then
      ImGui.Text("Wall: none")
    else
      ImGui.Text("Wall: (no player)")
    end
  end

  ImGui.Text(string.format("Frame: %.2f ms   Raycast: %.3f ms",
    WebSlinger.timing.frameMs, WebSlinger.timing.raycastMs))
end

Raycast.IsGrounded = isGrounded
Raycast.UpdateProbe = updateWallProbe
Raycast.DrawProbe = drawRaycastOverlay

--- Puts ExecuteSmartRaycast, the debug switch and tunables, the probe and the timing on the mod object.
function Raycast.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
  mod.ExecuteSmartRaycast = Raycast.ExecuteSmartRaycast
end

return Raycast

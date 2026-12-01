-- PlayerGlue: the one place WebSlinger asks the game about V and her camera, and writes back to
-- them (C2WS-T82).
--
-- CET glue, no rules: each call does exactly what the code that used it did before, including
-- which calls are pcall-guarded, so moving it here changed no behaviour. Before C2WS-T82 the
-- camera-forward read with its V-facing fallback was written three times (the swing's aim
-- heading, the direct-aim ray and the cable's camera basis), and the teleport, velocity, tilt,
-- FOV, god-mode, projection and overlay calls sat inside the swing, wall and drawing code of two
-- epics. Mods.Cyberpunk2077.ShootDodge keeps its own copy of the camera read and the overlay seed
-- (its PlayerGlue.lua); the two mods share no code (no Cyberpunk kit exists, R35).

local PlayerGlue = {}

-- The active camera's forward (Vector4, pitch included), or nil when the camera system can't be
-- read. The cable needs the real camera and draws nothing without it.
function PlayerGlue.CameraForward()
  local ok, fwd = pcall(function() return Game.GetCameraSystem():GetActiveCameraForward() end)
  if ok and fwd ~= nil then return fwd end
  return nil
end

-- V's own facing (her world forward).
function PlayerGlue.Facing(player)
  return player:GetWorldForward()
end

-- Where the player is looking: the camera's forward, falling back to V's own facing when the
-- camera system can't be read. Not normalized; nil only if V's facing is nil too.
function PlayerGlue.LookForward(player)
  local fwd = PlayerGlue.CameraForward()
  if fwd == nil then fwd = PlayerGlue.Facing(player) end
  return fwd
end

-- Writes V's position (Vector4 or { x, y, z }), keeping her current yaw so mouse look is never
-- fought. Returns false when the teleportation facility is unavailable.
function PlayerGlue.Teleport(player, p)
  local facility = Game.GetTeleportationFacility()
  if facility == nil then return false end
  facility:Teleport(player, Vector4.new(p.x, p.y, p.z, 1.0), EulerAngles.new(0.0, 0.0, player:GetWorldYaw()))
  return true
end

-- Writes V's velocity through her locomotion component. Returns false if the call is unavailable
-- or errors, so the caller can fall back to driving her position by teleport.
function PlayerGlue.SetLinearVelocity(player, v)
  local ok = pcall(function()
    player:GetLocomotionComponent():SetLinearVelocity(Vector4.new(v.x, v.y, v.z, 0.0))
  end)
  return ok
end

-- Rolls the camera to degrees over the engine's own blendTime.
function PlayerGlue.SetCameraTilt(degrees, blendTime)
  pcall(function()
    Game.GetCameraSystem():SetCameraTilt(degrees, blendTime)
  end)
end

-- V's first-person camera component, or nil.
local function fppCamera()
  local player = Game.GetPlayer()
  if player == nil then return nil end
  local ok, cam = pcall(function() return player:GetFPPCameraComponent() end)
  if ok then return cam end
  return nil
end

-- The first-person FOV in degrees, or nil when it can't be read.
function PlayerGlue.GetFov()
  local cam = fppCamera()
  local ok, base = false, nil
  if cam ~= nil then ok, base = pcall(function() return cam:GetFOV() end) end
  if ok and type(base) == "number" then return base end
  return nil
end

-- Sets the first-person FOV. Returns false when there is no camera to write to.
function PlayerGlue.SetFov(value)
  local cam = fppCamera()
  if cam == nil then return false end
  return pcall(function() cam:SetFOV(value) end)
end

-- Adds (on) or removes (off) Invulnerable god mode on V under the given reason name only, so it
-- never touches god mode from any other source (debug menus, quests). Returns true on success.
function PlayerGlue.SetInvulnerable(player, on, reason)
  return pcall(function()
    local gms = Game.GetGodModeSystem()
    local id = player:GetEntityID()
    if on then
      gms:AddGodMode(id, gameGodModeType.Invulnerable, CName.new(reason))
    else
      gms:RemoveGodMode(id, gameGodModeType.Invulnerable, CName.new(reason))
    end
  end)
end

-- Projects a world point to screen pixels (x, y), or nil when there is no camera or the point's
-- normalized device coordinates lie beyond maxNdc on either axis; rejectBehind also drops points
-- behind the camera.
function PlayerGlue.WorldToScreen(point, maxNdc, rejectBehind)
  local camera = Game.GetCameraSystem()
  if camera == nil then return nil end
  local ndc = camera:ProjectPoint(point)
  if ndc == nil or (rejectBehind and ndc.z <= 0) or math.abs(ndc.x) > maxNdc or math.abs(ndc.y) > maxNdc then
    return nil
  end
  local width, height = GetDisplayResolution()
  return (ndc.x + 1.0) * 0.5 * width, (1.0 - ndc.y) * 0.5 * height
end

-- Whether the CET overlay is open right now (for seeding at load, since a "Reload all mods" with
-- the overlay open never fires onOverlayOpen).
function PlayerGlue.IsOverlayVisible()
  local okVis, vis = pcall(function() return CET and CET.IsOverlayVisible and CET.IsOverlayVisible() end)
  return okVis and vis and true or false
end

return PlayerGlue

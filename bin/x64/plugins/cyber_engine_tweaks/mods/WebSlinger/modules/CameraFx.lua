-- CameraFx: the camera polish (moved out of init.lua by C2WS-T84): the eased wall-run roll, the
-- impact shake and FOV punch on a latch or wall-jump (C2WS-T13) and the speed FOV while swinging
-- (C2WS-T36), with one saved base FOV that always goes back. Install(mod) puts the polish tunables,
-- the live fx state, PlayImpactFeedback and SetCameraTilt on the mod object.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local States = require("modules/StateMachine").States
local smooth = VecMath.smooth
local rawCameraTilt = PlayerGlue.SetCameraTilt

local CameraFx = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by CameraFx.Install

-- The polish tunables and live state. Install puts each on the mod object.
local fields = {}

-- ---------------------------------------------------------------------------------------------
-- Polish (C2WS-T13): eased camera tilt and impact feedback
--
-- The wall-run tilt is no longer one flat SetCameraTilt(target, blend) call: the mod owns the roll
-- and eases it (smoothstep) from where it is toward the target over CameraTiltTime, writing it with
-- a zero engine blend each tick it changes. A wall-latch impact and a wall-jump launch add a short
-- decaying roll shake on top of that and a quick FOV punch (fast rise, eased return). The whole
-- step is a few arithmetic ops plus at most two pcall'd engine writes, and only while an effect is
-- live (idle ticks return at once); its own cost is timed for the debug panel next to the T1
-- frame-time counter.
-- ---------------------------------------------------------------------------------------------

fields.polish = {
  ShakeAmplitudeDeg = 2.0, -- peak roll of the impact shake (latch); a jump plays JumpScale of it
  ShakeDuration = 0.22,    -- seconds the shake takes to decay to nothing
  ShakeFrequency = 18.0,   -- shake oscillations per second
  FovPunchDeg = 5.0,       -- FOV added at the peak of the punch (latch); a jump plays JumpScale of it
  FovPunchRise = 0.05,     -- seconds to reach the peak
  FovPunchFall = 0.25,     -- seconds to ease back to the base FOV
  JumpScale = 0.7,         -- wall-jump launch strength relative to a wall-latch impact
  -- Speed FOV (C2WS-T36): while SLINGING or carrying swing momentum the FOV widens with swing speed
  -- (|swing.vel|), base + clamp((speed - Start) / (Full - Start), 0, 1) * MaxDeg, eased by Smoothing.
  SpeedFov = true,         -- off = no speed FOV (the punch still plays)
  SpeedFovStart = 12.0,    -- m/s where the FOV starts to widen
  SpeedFovFull = 35.0,     -- m/s where it reaches SpeedFovMaxDeg
  SpeedFovMaxDeg = 12.0,   -- FOV added at full speed
  SpeedFovSmoothing = 0.35, -- seconds, time constant of the ease toward the target (never snaps)
}

-- Live polish state. Written only by setCameraTilt, PlayImpactFeedback and updatePolish.
fields.fx = {
  tilt = 0.0,           -- current eased roll (degrees), before shake
  tiltFrom = 0.0,
  tiltTo = 0.0,
  tiltTime = 0.0,
  tiltDuration = 0.0,
  applied = 0.0,        -- last roll written to the camera (tilt + shake)
  shakeTime = nil,      -- seconds since the shake started, nil when none
  shakeAmp = 0.0,
  -- One saved base FOV shared by the punch and the speed FOV (C2WS-T36): captured once when the
  -- first of them starts, written back exactly when both are done. nil when neither is live.
  fovBase = nil,
  fovTime = 0.0,
  fovPunch = 0.0,       -- peak degrees of the live punch, 0 when none
  speedFov = 0.0,       -- current eased speed-FOV offset (degrees)
  speedFovTarget = 0.0, -- what speedFov is easing toward, for the debug panel
  fovApplied = nil,     -- last FOV written, so an unchanged value is not rewritten
  costMs = 0.0,         -- smoothed per-tick cost of updatePolish, for the frame-time check
  lastImpulse = "(none yet)",
  impulseCount = 0,
}

local function easeInOut(t)
  if t <= 0.0 then return 0.0 end
  if t >= 1.0 then return 1.0 end
  return t * t * (3.0 - 2.0 * t)
end

local setFov = PlayerGlue.SetFov

-- Ends every FOV effect (punch and speed FOV) at once, putting the player's base FOV back exactly.
local function endFovPunch()
  local fx = WebSlinger.fx
  if fx.fovBase ~= nil then setFov(fx.fovBase) end
  fx.fovBase, fx.fovPunch, fx.fovApplied = nil, 0.0, nil
  fx.speedFov, fx.speedFovTarget = 0.0, 0.0
end

-- Saves the player's FOV as the shared base if no effect holds it yet. Only ever called while
-- fovBase is nil, i.e. while the camera is at the player's own FOV. Returns true if a base is held.
local function captureFovBase()
  local fx = WebSlinger.fx
  if fx.fovBase ~= nil then return true end
  local base = PlayerGlue.GetFov()
  if base ~= nil then
    fx.fovBase, fx.fovApplied = base, base
    return true
  end
  return false
end

-- Speed-FOV target (degrees over base) for this tick: 0 unless the mod is on and V is swinging or
-- carrying swing momentum, so landing, CLIMBING, WALLRUNNING and disabling all ease it back.
local function speedFovTarget()
  local p, s = WebSlinger.polish, WebSlinger.swing
  if not p.SpeedFov or not WebSlinger.enabled or p.SpeedFovMaxDeg <= 0.0 then return 0.0 end
  if WebSlinger.state ~= States.SLINGING and not s.carry then return 0.0 end
  local v = s.vel
  if v == nil then return 0.0 end
  local speed = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
  local span = math.max(p.SpeedFovFull - p.SpeedFovStart, 1e-3)
  local k = (speed - p.SpeedFovStart) / span
  if k <= 0.0 then return 0.0 end
  if k > 1.0 then k = 1.0 end
  return k * p.SpeedFovMaxDeg
end

--- Sets the camera roll target. The roll eases there over blendTime (the per-tick write happens in
-- updatePolish).
local function setCameraTilt(degrees, blendTime)
  local fx = WebSlinger.fx
  fx.tiltFrom, fx.tiltTo = fx.tilt, degrees
  fx.tiltTime, fx.tiltDuration = 0.0, math.max(blendTime or 0.0, 0.0)
end

--- Impact feedback: a decaying roll shake plus an FOV punch. strength scales both (1 = a full
-- wall-latch impact). label names the event for the debug panel.
function CameraFx.PlayImpactFeedback(strength, label)
  local p, fx = WebSlinger.polish, WebSlinger.fx
  fx.shakeTime, fx.shakeAmp = 0.0, p.ShakeAmplitudeDeg * strength
  if p.FovPunchDeg * strength > 0.0 then
    -- Shares the base with the speed FOV: never re-read GetFOV mid-effect (that would save a
    -- widened FOV as the base and leave it behind).
    if captureFovBase() then
      fx.fovTime, fx.fovPunch = 0.0, p.FovPunchDeg * strength
    end
  end
  fx.impulseCount = fx.impulseCount + 1
  fx.lastImpulse = string.format("#%d %s (x%.2f)%s", fx.impulseCount, label, strength,
    fx.fovBase == nil and "  [FOV unavailable]" or "")
end

--- One polish tick (every onUpdate, also while the mod is disabled so an exit tilt still eases
-- back). Returns immediately when nothing is animating.
local function updatePolish(dt)
  local p, fx = WebSlinger.polish, WebSlinger.fx
  local tiltBusy = fx.tilt ~= fx.tiltTo or fx.applied ~= fx.tiltTo
  if not tiltBusy and fx.shakeTime == nil and fx.fovBase == nil
    and (WebSlinger.state ~= States.SLINGING and not WebSlinger.swing.carry) then return end
  local started = os.clock()

  -- Eased tilt.
  if fx.tilt ~= fx.tiltTo then
    fx.tiltTime = fx.tiltTime + dt
    if fx.tiltDuration <= 0.0 or fx.tiltTime >= fx.tiltDuration then
      fx.tilt = fx.tiltTo
    else
      fx.tilt = fx.tiltFrom + (fx.tiltTo - fx.tiltFrom) * easeInOut(fx.tiltTime / fx.tiltDuration)
    end
  end

  -- Shake: a sine roll under a linear decay envelope.
  local shake = 0.0
  if fx.shakeTime ~= nil then
    fx.shakeTime = fx.shakeTime + dt
    if p.ShakeDuration <= 0.0 or fx.shakeTime >= p.ShakeDuration then
      fx.shakeTime = nil
    else
      local decay = 1.0 - fx.shakeTime / p.ShakeDuration
      shake = fx.shakeAmp * decay * math.sin(fx.shakeTime * p.ShakeFrequency * 2.0 * math.pi)
    end
  end

  local roll = fx.tilt + shake
  if math.abs(roll - fx.applied) > 1e-3 or (shake == 0.0 and roll ~= fx.applied) then
    rawCameraTilt(roll, 0.0)
    fx.applied = roll
  end

  -- Speed FOV (C2WS-T36): exponential ease of the offset toward the speed target. The base is
  -- captured only when the offset first needs to rise; it is never re-read while held.
  local target = speedFovTarget()
  fx.speedFovTarget = target
  if target > 0.0 and fx.fovBase == nil then captureFovBase() end
  if fx.fovBase == nil then
    fx.speedFov = 0.0
  elseif fx.speedFov ~= target then
    local tau = math.max(p.SpeedFovSmoothing, 1e-3)
    fx.speedFov = fx.speedFov + (target - fx.speedFov) * (1.0 - math.exp(-dt / tau))
    if math.abs(fx.speedFov - target) < 0.01 then fx.speedFov = target end
  end

  -- FOV punch: linear rise, smoothstep fall, added on top of the speed FOV (so it settles back to
  -- the speed FOV, not to the base).
  local punch = 0.0
  if fx.fovPunch > 0.0 then
    fx.fovTime = fx.fovTime + dt
    local k
    if fx.fovTime < p.FovPunchRise then
      k = fx.fovTime / math.max(p.FovPunchRise, 1e-3)
    else
      k = 1.0 - easeInOut((fx.fovTime - p.FovPunchRise) / math.max(p.FovPunchFall, 1e-3))
    end
    if k <= 0.0 then fx.fovPunch = 0.0 else punch = fx.fovPunch * k end
  end

  -- One writer for the FOV: base + speed + punch. Both done -> the exact saved base goes back.
  if fx.fovBase ~= nil then
    if fx.fovPunch <= 0.0 and fx.speedFov <= 0.0 then
      endFovPunch()
    else
      local fov = fx.fovBase + fx.speedFov + punch
      if fx.fovApplied == nil or math.abs(fov - fx.fovApplied) > 1e-3 then
        if setFov(fov) then
          fx.fovApplied = fov
        else
          -- Camera gone (load, menu): nothing to restore onto; drop the effects.
          fx.fovBase, fx.fovPunch, fx.fovApplied, fx.speedFov = nil, 0.0, nil, 0.0
        end
      end
    end
  end

  fx.costMs = smooth(fx.costMs, (os.clock() - started) * 1000.0)
end

--- Mod reload / game exit: puts the player's base FOV back and levels the camera roll, since a
-- reloaded instance would save a widened FOV (speed FOV / punch) as the player's base and keep it.
function CameraFx.Shutdown()
  endFovPunch()
  if WebSlinger.fx.applied ~= 0.0 then rawCameraTilt(0.0, 0.0) end
end

--- The polish section of the settings window: its cost, last feedback, tunables and speed FOV.
function CameraFx.DrawOverlay()
  local pp, fx = WebSlinger.polish, WebSlinger.fx
  ImGui.Text("Polish: eased tilt + impact shake/FOV punch + speed FOV")
  ImGui.Text(string.format("Polish cost: %.3f ms/tick (while animating)   Roll: %.1f deg", fx.costMs, fx.applied))
  ImGui.Text("Last impact feedback: " .. tostring(fx.lastImpulse))
  pp.ShakeAmplitudeDeg = ImGui.SliderFloat("Impact shake (deg)", pp.ShakeAmplitudeDeg, 0.0, 6.0)
  pp.ShakeDuration = ImGui.SliderFloat("Impact shake time", pp.ShakeDuration, 0.0, 1.0)
  pp.FovPunchDeg = ImGui.SliderFloat("Impact FOV punch (deg)", pp.FovPunchDeg, 0.0, 15.0)
  pp.JumpScale = ImGui.SliderFloat("Wall-jump feedback scale", pp.JumpScale, 0.0, 1.5)
  -- Speed FOV (C2WS-T36).
  pp.SpeedFov = ImGui.Checkbox("Speed FOV while swinging", pp.SpeedFov)
  ImGui.Text(string.format("Speed FOV: +%.1f deg (target +%.1f)   Base FOV: %s", fx.speedFov,
    fx.speedFovTarget, fx.fovBase ~= nil and string.format("%.1f", fx.fovBase) or "(player's, untouched)"))
  pp.SpeedFovStart = ImGui.SliderFloat("Speed FOV start (m/s)", pp.SpeedFovStart, 0.0, 40.0)
  pp.SpeedFovFull = ImGui.SliderFloat("Speed FOV full (m/s)", pp.SpeedFovFull, 1.0, 60.0)
  pp.SpeedFovMaxDeg = ImGui.SliderFloat("Speed FOV max (deg)", pp.SpeedFovMaxDeg, 0.0, 25.0)
  pp.SpeedFovSmoothing = ImGui.SliderFloat("Speed FOV smoothing (s)", pp.SpeedFovSmoothing, 0.05, 1.5)
end

CameraFx.SetCameraTilt = setCameraTilt
CameraFx.Update = updatePolish

--- Puts the polish tunables, the live fx state, PlayImpactFeedback and SetCameraTilt on the mod object.
function CameraFx.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
  mod.PlayImpactFeedback = CameraFx.PlayImpactFeedback
  mod.SetCameraTilt = setCameraTilt
end

return CameraFx

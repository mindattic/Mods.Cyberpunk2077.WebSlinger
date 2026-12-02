-- WebSlinger: Mantis Blade wall-climb, wall-run/jump, and web-sling traversal for Cyberpunk 2077.
-- This file is the composition root (C2WS-T80): it builds the mod object, installs every behaviour
-- module onto it, routes the one Jump press, and runs the CET event handlers in one frame order.
-- Each behaviour lives in modules/ (split out of this file by C2WS-T84) and draws its own section
-- of the settings window:
--   StateMachine (C2WS-T5, T12), Raycast (C2WS-T4), Sling (C2WS-T6, T30, T32, T33, T35),
--   Anchor (C2WS-T30, T34), Rope (C2WS-T25, T26, T29), WallImpact (C2WS-T7), Climb (C2WS-T8),
--   WallRun (C2WS-T9, T10, T21), WallJump (C2WS-T11), CameraFx (C2WS-T13, T36), PeterText (C2WS-T17);
--   shared: Input (C2WS-T83), PlayerGlue (C2WS-T82), VecMath and WorldDraw.
-- See docs/DESIGN.md in the repo root for the states, the raycast API notes, and the design decisions.

-- C2WS-T83: the one reader of the game's move axes and Jump.
local Input = require("modules/Input")
-- C2WS-T82: every read and write of V and her camera (teleport, velocity, tilt, FOV, god mode).
local PlayerGlue = require("modules/PlayerGlue")
-- C2WS-T84: one module per behaviour. Stateless helpers are required where they are used; each
-- behaviour module gets the mod object (below) through its Install, so no module relies on CET's
-- require handing every caller one shared table.
local VecMath = require("modules/VecMath")
local StateMachine = require("modules/StateMachine")
local Raycast = require("modules/Raycast")
local Sling = require("modules/Sling")
local Anchor = require("modules/Anchor")
local CameraFx = require("modules/CameraFx")
local Rope = require("modules/Rope")
local Intro = require("modules/PeterText")
local WallImpact = require("modules/WallImpact")
local Climb = require("modules/Climb")
local WallRun = require("modules/WallRun")
local WallJump = require("modules/WallJump")

local WebSlinger = {
  -- C2WS-T16: release version; tools/package.ps1 names dist/WebSlinger-<version>.zip from it.
  version = "1.0.0",
  enabled = false,
}

-- Every behaviour puts its tunables, live state and public functions on the mod object. Each
-- Install only adds fields and hooks, so the order does not matter beyond StateMachine first
-- (the others set their state's hooks in its table).
StateMachine.Install(WebSlinger)
Raycast.Install(WebSlinger)
Sling.Install(WebSlinger)
Anchor.Install(WebSlinger)
CameraFx.Install(WebSlinger)
Rope.Install(WebSlinger)
Intro.Install(WebSlinger)
WallImpact.Install(WebSlinger)
Climb.Install(WebSlinger, Input)
WallRun.Install(WebSlinger, Input)
WallJump.Install(WebSlinger)

local States = WebSlinger.States
local smooth = VecMath.smooth

-- One Jump press (C2WS-T83, read once by modules/Input.lua) goes to the queue of the state V is in
-- when she presses it: CLIMBING's own queue (the climb tick wall-jumps), every other state's to
-- run.jumpQueued (NONE: manual wall-run, latch or web; WALLRUNNING: wall-jump off the run, C2WS-T11;
-- SLINGING: a tap always lets go of the web, C2WS-T30). Only queues; the onUpdate tick does the
-- work. The C2WS-T27 diagnostic print confirms each press was seen, whatever the state.
local function routeJumpPress()
  if WebSlinger.state == States.CLIMBING then
    WebSlinger.climbing.jumpQueued = true
  else
    WebSlinger.run.jumpQueued = true
  end
  print(string.format("[WebSlinger] jump observed, queued (state=%s)", WebSlinger.state))
end

-- The jump dispatch and the wall-run tick: consumes a queued jump press and runs the wall-run
-- physics. onUpdate only.
-- The queued jump tap is the single trigger for every jump action: WALLRUNNING wall-jumps;
-- SLINGING always lets go of the web with momentum carry, anywhere in the arc (C2WS-T30), boosted
-- forward if the tap lands near the bottom of the arc (C2WS-T35); NONE
-- tries the side wall-run probe first, the head-on latch probe only if it found nothing, and, if V
-- is airborne, shoots a web at the crosshair only if neither found a wall, so one tap triggers at
-- most one.
local function updateWallRun(dt)
  local r = WebSlinger.run
  local jump = r.jumpQueued
  r.jumpQueued = false
  if WebSlinger.state == States.WALLRUNNING then
    if jump and WebSlinger.WallJump() then return end
    WebSlinger.UpdateWallHangPhysics(dt)
  elseif jump and WebSlinger.state == States.SLINGING then
    WebSlinger.TapReleaseSling()
    print("[WebSlinger] jump dispatch: SLINGING, " .. tostring(WebSlinger.swing.lastRelease))
  elseif jump and WebSlinger.state == States.NONE then
    print("[WebSlinger] jump dispatch: NONE, trying wall-run then wall-latch then jump-sling")
    if not WebSlinger.TryManualWallRun() and not WebSlinger.TryManualWallLatch()
      and not WebSlinger.TryJumpSling() then
      -- C2WS-T27: the probes above only fire at the instant of the press, within
      -- ManualLatchDistance -- a running jump started further out from the wall never catches
      -- it that way. Keep retrying the head-on probe (fresh position/heading each tick, same as
      -- a jump press) for AirborneLatchWindow seconds while V is actually airborne, so she still
      -- latches once the jump's own arc carries her close enough.
      r.airborneLatchTime = WebSlinger.wallrun.AirborneLatchWindow
      print(string.format(
        "[WebSlinger] jump dispatch: all three probes declined, press falls through to the game's own jump (retrying wall-latch for %.2f s while airborne)",
        r.airborneLatchTime))
    end
  elseif r.airborneLatchTime > 0 and WebSlinger.state == States.NONE then
    local player = Game.GetPlayer()
    local grounded = player == nil or Raycast.IsGrounded(player:GetWorldPosition())
    if grounded or WebSlinger.TryManualWallLatch() then
      r.airborneLatchTime = 0.0
    else
      r.airborneLatchTime = r.airborneLatchTime - dt
    end
  end
end

-- C2WS-T46: the WebSlinger settings/readout window shows only while the CET overlay is open (as
-- the README's first-run steps describe), not over gameplay. The cable, the Peter Parker text and
-- the opt-in raycast debug lines are in-world visuals and still draw with the overlay closed.
WebSlinger.overlayOpen = false
-- C2WS-T47: seed from the live state, since a "Reload all mods" with the overlay open never fires onOverlayOpen.
if PlayerGlue.IsOverlayVisible() then WebSlinger.overlayOpen = true end
registerForEvent("onOverlayOpen", function() WebSlinger.overlayOpen = true end)
registerForEvent("onOverlayClose", function() WebSlinger.overlayOpen = false end)

registerForEvent("onInit", function()
  print("[WebSlinger] loaded (web-sling, wall-run, wall-jump and climb on Jump)")
  Input.onJumpPressed = routeJumpPress
  Input.Install()
end)

-- Mod reload / game exit: undo what this instance holds on the engine side, since a reloaded
-- instance starts with fresh state and would never remove the climb god-mode flag, and would save a
-- widened FOV (speed FOV / punch) as the player's base and keep it.
registerForEvent("onShutdown", function()
  Climb.Shutdown()
  CameraFx.Shutdown()
end)

registerForEvent("onUpdate", function(deltaTime)
  WebSlinger.timing.frameMs = smooth(WebSlinger.timing.frameMs, deltaTime * 1000.0)

  -- Polish (C2WS-T13) runs even while disabled so an exit tilt eases back and a punch ends cleanly.
  CameraFx.Update(math.min(deltaTime, 0.05))

  -- A stuck climb god-mode flag is released once a player is back (C2WS-T8).
  Climb.RetryGodModeRelease()

  if WebSlinger.enabled or WebSlinger.debugRaycast then
    Raycast.UpdateProbe()
  else
    WebSlinger.probe.valid = false
  end

  if not WebSlinger.enabled then
    if WebSlinger.state == States.SLINGING then Sling.Release("mod disabled", false) end
    if WebSlinger.state == States.CLIMBING then Climb.Exit("mod disabled", nil) end
    if WebSlinger.state == States.WALLRUNNING then WebSlinger.EndWallRun("mod disabled", false) end
    WebSlinger.run.jumpQueued = false
    WebSlinger.run.airborneLatchTime = 0.0
    WebSlinger.swing.carry = false
    WebSlinger.swing.lastPos = nil
    WebSlinger.wj.flying, WebSlinger.wj.landedAt, WebSlinger.wj.landedFacing = false, nil, false
    return
  end

  -- Clamp the step so a hitch (menu, loading) can't fling V across the map in one tick.
  local dt = math.min(deltaTime, 0.05)
  WallJump.Update(dt)
  Sling.Update(dt)
  WebSlinger.UpdateClimb(dt)
  updateWallRun(dt)
end)

registerForEvent("onDraw", function()
  if WebSlinger.debugRaycast then
    Raycast.DrawProbe()
  end
  Rope.Draw()
  Intro.Draw()

  if not WebSlinger.overlayOpen then return end -- C2WS-T46
  if not ImGui.Begin("WebSlinger") then
    ImGui.End()
    return
  end

  -- CET's ImGui.Checkbox returns (value, pressed).
  local changed
  WebSlinger.enabled, changed = ImGui.Checkbox("Enabled", WebSlinger.enabled)
  StateMachine.DrawOverlay()

  Raycast.DrawOverlay()
  ImGui.Separator()
  Sling.DrawOverlay()
  Anchor.DrawOverlay()
  Rope.DrawOverlay()
  ImGui.Separator()
  WallImpact.DrawOverlay()
  Climb.DrawOverlay()
  ImGui.Separator()
  WallRun.DrawOverlay()
  ImGui.Separator()
  WallJump.DrawOverlay()
  ImGui.Separator()
  CameraFx.DrawOverlay()
  ImGui.Separator()
  Intro.DrawOverlay()

  ImGui.End()
end)

return WebSlinger

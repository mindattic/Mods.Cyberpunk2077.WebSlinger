-- Rope: the visible swing cable (moved out of init.lua by C2WS-T84): a thick glowing line from V's
-- hand to the anchor, clipped at the camera's near plane (C2WS-T25), starting at her right-hand
-- slot when one resolves (C2WS-T26, cosmetic only, never touches her equipment) and otherwise just
-- below the frame (C2WS-T29). Install(mod) puts the cable tunables and the monowire hand state on
-- the mod object.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local WorldDraw = require("modules/WorldDraw")
local vec4, lengthOf, normalized = VecMath.vec4, VecMath.lengthOf, VecMath.normalized
local drawWorldPoint = WorldDraw.Point

local Rope = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by Rope.Install

-- The cable's tunables and the monowire hand state. Install puts each on the mod object.
local fields = {
  -- Visible swing cable (C2WS-T25) tunables. In first person V's real hand point (her body centre)
  -- sits under the camera, so the cable is drawn from a point just ahead of the camera, offset to
  -- the lower right where V's right hand shows on screen. Distances in metres along the camera axes.
  rope = {
    thickness = 4.0,            -- core cable width in pixels (the old debug line was 2.0)
    color = { 0.10, 0.85, 1.00, 0.95 },  -- electric cyan; never the debug overlay's green/red/yellow
    glowScale = 3.0,            -- soft halo drawn under the core, this many times its width
    glowAlpha = 0.25,           -- halo opacity relative to the core colour
    anchorRadius = 5.0,         -- dot at the anchor end, pixels
    -- C2WS-T29: centred and dropped below the visible frame (reads as coming from around V's
    -- belly/belt line) instead of hovering as a visible dot in the lower-right of view.
    handForward = 0.5,          -- cable start: this far ahead of the camera
    handRight = 0.0,            -- ... this far to its right (centred)
    handDown = 1.0,             -- ... and this far below it (pushes it below the visible frame)
    cameraHeight = 1.7,         -- camera height above V's feet, for the start point and clipping
    nearClip = 0.1,             -- parts of the cable closer than this to the camera plane are cut
  },
}

-- ---------------------------------------------------------------------------------------------
-- Monowire hand anchor (C2WS-T26), cosmetic only.
--
-- Showing the real Monowire model deploying is not reachable from CET Lua alone without touching
-- V's real equipment (see docs/DESIGN.md, "Gap: no Monowire model from CET"), so this ships the
-- documented fallback: the swing line starts at V's right-hand attachment slot instead of a fixed
-- point above her feet, so the wire reads as fired from her hand. Read-only: it only queries a slot
-- transform, never equips, draws, holsters or spawns anything, so V's weapon/cyberware state is
-- untouched before, during and after a swing. Every engine call is pcall-guarded; if no candidate
-- slot resolves (or a reading is implausible) the line falls back to an estimated hand point.
-- ---------------------------------------------------------------------------------------------

fields.monowire = {
  -- Player components and slot names tried in order; the first pair that returns a transform wins.
  components = { "Item_Attachment_Slot", "AttachmentSlots", "SlotComponent" },
  slots = { "RightHand", "WeaponRight", "r_hand", "RightArm" },
  MaxSlotOffset = 2.5,   -- a slot reading farther than this from the estimated hand is rejected
  FallbackReach = 0.35,  -- fallback: hand point this far from the shoulder toward the anchor
  -- Live state (written only by monowireHandPoint, read by the debug panel).
  resolvedFor = -1,      -- swing.attachCount the slot was resolved for (re-resolved each swing)
  component = nil,       -- cached slot component for the current swing
  slot = nil,            -- CName of the working slot for the current swing
  source = "(no swing yet)",
}

-- Reads a world position from a slot component's slot. CET hands an `out` parameter back as an
-- extra return value, but older builds fill the struct passed in, so both are accepted.
local function readSlotPosition(component, slotName)
  local ok, pos = pcall(function()
    local wt = WorldTransform.new()
    local found, outWt = component:GetSlotTransform(slotName, wt)
    if found == false then return nil end
    local t = (type(outWt) == "userdata") and outWt or wt
    return WorldPosition.ToVector4(WorldTransform.GetWorldPosition(t))
  end)
  if not ok or pos == nil or pos.x == nil then return nil end
  -- An unfilled transform reads as the world origin; never anchor the wire there.
  if pos.x == 0 and pos.y == 0 and pos.z == 0 then return nil end
  return pos
end

local function resolveHandSlot(player, estimate)
  local m = WebSlinger.monowire
  m.component, m.slot = nil, nil
  for _, compName in ipairs(m.components) do
    local okc, comp = pcall(function() return player:FindComponentByName(CName.new(compName)) end)
    if okc and comp ~= nil then
      for _, slotName in ipairs(m.slots) do
        local slot = CName.new(slotName)
        local p = readSlotPosition(comp, slot)
        if p ~= nil and lengthOf({ x = p.x - estimate.x, y = p.y - estimate.y, z = p.z - estimate.z })
            <= m.MaxSlotOffset then
          m.component, m.slot = comp, slot
          m.source = compName .. "/" .. slotName
          return p
        end
      end
    end
  end
  m.source = "estimate (no hand slot readable)"
  return nil
end

-- World point the swing line starts from: V's right-hand slot while it resolves, else an estimate
-- (shoulder height, reaching a little toward the anchor). Called from onDraw while grappling.
local function monowireHandPoint()
  local s, m = WebSlinger.swing, WebSlinger.monowire
  local shoulder = vec4(s.pos.x, s.pos.y, s.pos.z + WebSlinger.sling.handHeight)

  local toAnchor = normalized(Vector4.new(s.anchor.x - shoulder.x, s.anchor.y - shoulder.y,
    s.anchor.z - shoulder.z, 0.0))
  local estimate = shoulder
  if toAnchor ~= nil then
    estimate = vec4(shoulder.x + toAnchor.x * m.FallbackReach, shoulder.y + toAnchor.y * m.FallbackReach,
      shoulder.z + toAnchor.z * m.FallbackReach)
  end

  local player = Game.GetPlayer()
  if player == nil then return estimate, false end
  local p = nil
  if m.resolvedFor ~= s.attachCount then
    m.resolvedFor = s.attachCount
    p = resolveHandSlot(player, estimate)
  elseif m.component ~= nil then
    p = readSlotPosition(m.component, m.slot)
    if p ~= nil and lengthOf({ x = p.x - estimate.x, y = p.y - estimate.y, z = p.z - estimate.z })
        > m.MaxSlotOffset then
      p = nil
    end
  end
  -- Second return: true only when the point came from a slot reading this frame.
  return p or estimate, p ~= nil
end

-- Projects a world point that is known to be in front of the camera. Unlike worldToScreen it keeps
-- points far off-screen (ImGui clips the line to the display), so a long cable whose anchor sits
-- above the top edge of the view still draws its visible part instead of vanishing entirely.
local function projectInFront(point)
  return PlayerGlue.WorldToScreen(point, 100.0, false)
end

-- Camera position estimate and unit axes (forward, right, up) for the cable, or nil.
local function ropeCamera(s, rc)
  local fwd = PlayerGlue.CameraForward()
  if fwd == nil then return nil end
  local flen = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y + fwd.z * fwd.z)
  if flen < 1e-4 then return nil end
  local f = { x = fwd.x / flen, y = fwd.y / flen, z = fwd.z / flen }
  -- Right = forward x world up (flat); up = right x forward.
  local rx, ry = f.y, -f.x
  local rlen = math.sqrt(rx * rx + ry * ry)
  if rlen < 1e-4 then rx, ry = 1.0, 0.0 else rx, ry = rx / rlen, ry / rlen end
  return {
    pos = { x = s.pos.x, y = s.pos.y, z = s.pos.z + rc.cameraHeight },
    f = f,
    r = { x = rx, y = ry, z = 0.0 },
    u = { x = ry * f.z, y = -rx * f.z, z = rx * f.y - ry * f.x },
  }
end

-- Default cable start: just ahead of the camera, lower right, where V's right hand shows.
local function ropeCameraHandPoint(cam, rc)
  local c, f, r, u = cam.pos, cam.f, cam.r, cam.u
  return vec4(c.x + f.x * rc.handForward + r.x * rc.handRight - u.x * rc.handDown,
    c.y + f.y * rc.handForward + r.y * rc.handRight - u.y * rc.handDown,
    c.z + f.z * rc.handForward + r.z * rc.handRight - u.z * rc.handDown)
end

-- The visible cable while swinging (C2WS-T25): from V's hand to the anchor, rebuilt every frame
-- from the live swing state so both ends track the arc, and gone the frame IsGrappling drops. The
-- segment is clipped against the camera's near plane in world space first: the old version dropped
-- the whole line whenever either end was off screen or behind the camera, which is most of a swing
-- (the anchor sits high above the view and V's body-centre hand point is under the camera).
local function drawRope()
  local s = WebSlinger.swing
  if not WebSlinger.IsGrappling or s.anchor == nil or s.pos == nil then return end
  local rc = WebSlinger.rope
  local cam = ropeCamera(s, rc)
  if cam == nil then return end
  local hand = ropeCameraHandPoint(cam, rc)
  -- V's right-hand slot (C2WS-T26) when one resolved; its body-centre estimate sits under the
  -- first-person camera, so without a slot the camera-relative start above is the better hand.
  -- Only a real slot reading this frame replaces it: a cached slot whose read fails (or is
  -- implausible) falls back to that same body-centre estimate, which is not the better hand.
  local slotHand, fromSlot = monowireHandPoint()
  if fromSlot then hand = slotHand end

  -- Near-plane clip: depth along the camera forward, keep only the part in front of nearClip.
  local c, f = cam.pos, cam.f
  local hx, hy, hz = hand.x, hand.y, hand.z
  local ax, ay, az = s.anchor.x, s.anchor.y, s.anchor.z
  local dh = (hx - c.x) * f.x + (hy - c.y) * f.y + (hz - c.z) * f.z
  local da = (ax - c.x) * f.x + (ay - c.y) * f.y + (az - c.z) * f.z
  if dh < rc.nearClip and da < rc.nearClip then return end
  if dh < rc.nearClip then
    local t = (rc.nearClip - dh) / (da - dh)
    hx, hy, hz = hx + (ax - hx) * t, hy + (ay - hy) * t, hz + (az - hz) * t
  elseif da < rc.nearClip then
    local t = (rc.nearClip - da) / (dh - da)
    ax, ay, az = ax + (hx - ax) * t, ay + (hy - ay) * t, az + (hz - az) * t
  end

  local sx, sy = projectInFront(vec4(hx, hy, hz))
  local ex, ey = projectInFront(vec4(ax, ay, az))
  if sx == nil or ex == nil then return end

  local drawList = ImGui.GetBackgroundDrawList()
  local col = rc.color
  local glow = ImGui.GetColorU32(col[1], col[2], col[3], col[4] * rc.glowAlpha)
  local core = ImGui.GetColorU32(col[1], col[2], col[3], col[4])
  -- Pale filament down the middle so it reads as a taut lit cable rather than a flat stroke.
  local hot = ImGui.GetColorU32(0.6 + 0.4 * col[1], 0.6 + 0.4 * col[2], 0.6 + 0.4 * col[3], col[4])
  ImGui.ImDrawListAddLine(drawList, sx, sy, ex, ey, glow, rc.thickness * rc.glowScale)
  ImGui.ImDrawListAddLine(drawList, sx, sy, ex, ey, core, rc.thickness)
  ImGui.ImDrawListAddLine(drawList, sx, sy, ex, ey, hot, math.max(1.0, rc.thickness * 0.35))
  if da >= rc.nearClip then
    drawWorldPoint(drawList, s.anchor, glow, rc.anchorRadius * 2.0)
    drawWorldPoint(drawList, s.anchor, core, rc.anchorRadius)
  end
end

--- The cable's section of the settings window: its look and where its hand end comes from.
function Rope.DrawOverlay()
  -- Swing cable look (C2WS-T25).
  local rc = WebSlinger.rope
  rc.thickness = ImGui.SliderFloat("Cable thickness", rc.thickness, 1.0, 12.0)
  local newColor, colorUsed = ImGui.ColorEdit4("Cable color", rc.color)
  if colorUsed and type(newColor) == "table" and #newColor >= 4 then rc.color = newColor end
  rc.glowScale = ImGui.SliderFloat("Cable glow width", rc.glowScale, 1.0, 6.0)
  rc.glowAlpha = ImGui.SliderFloat("Cable glow opacity", rc.glowAlpha, 0.0, 1.0)
  rc.handForward = ImGui.SliderFloat("Cable start ahead", rc.handForward, 0.2, 2.0)
  rc.handRight = ImGui.SliderFloat("Cable start right", rc.handRight, -1.0, 1.0)
  rc.handDown = ImGui.SliderFloat("Cable start down", rc.handDown, -0.5, 2.0)  -- C2WS-T29: widened
  -- Monowire hand anchor (C2WS-T26): cosmetic only, never touches V's equipment.
  local mw = WebSlinger.monowire
  ImGui.Text("Monowire: swing line starts at V's hand, source: " .. tostring(mw.source))
end

Rope.Draw = drawRope

--- Puts the cable tunables and the monowire hand state on the mod object.
function Rope.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
end

return Rope

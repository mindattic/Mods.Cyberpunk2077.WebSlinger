-- Anchor: where the web attaches (moved out of init.lua by C2WS-T84). The direct-aim ray at the
-- crosshair with its off-axis retries (C2WS-T30) and, only when every aimed ray misses, the
-- auto-anchor assist (C2WS-T34). Its tunables live in the sling table (mod.sling), as before.
-- Install(mod) puts FindAnchor on the mod object.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local vec4, normalized = VecMath.vec4, VecMath.normalized

local Anchor = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by Anchor.Install

-- Unit 3D direction the crosshair points along (the active camera's forward, pitch included), or
-- V's facing when the camera system can't be read. nil only if both are degenerate.
local function aimForward(player)
  local f = PlayerGlue.LookForward(player)
  if f == nil then return nil end
  return normalized(f)
end

--- Direct-aim anchor (C2WS-T30): one ray from the camera along its exact forward (the crosshair),
-- out to sling.AnchorMaxDistance; whatever it hits is the anchor, with no scoring and no search for
-- a "better" point nearby. The hit only has to be a sane attach point: at least minAnchorHeight
-- above V's feet (not the ground at her feet), at least minAnchorHorizontal away flat (not straight
-- overhead) and at least minAnchorDistance from her hand (room to swing). Only when the centre ray
-- misses or fails those checks are four rays aimToleranceDeg off-axis (up, left, right, down) tried,
-- so a thin edge just past the crosshair still catches. Only if every aimed ray fails does the
-- auto-anchor assist (C2WS-T34) run: a fan of rays pitched assistPitchDeg above horizontal at
-- assistYawDeg around V's travel direction, scored for being ahead, high and far enough forward.
-- Returns anchor (Vector4) and normal (Vector4), or nil, nil; the third return is a one-line
-- summary for the debug panel and the fourth is the path taken: "aimed", "assist" or "miss".
function Anchor.FindAnchor(player)
  local cfg = WebSlinger.sling
  local pos = player:GetWorldPosition()
  local f = aimForward(player)
  if f == nil then return nil, nil, "no aim direction", "miss" end
  local eye = vec4(pos.x, pos.y, pos.z + cfg.eyeHeight)
  local handZ = pos.z + cfg.handHeight

  -- Why a hit can't be an anchor, or nil if it can. Also returns the hand-to-hit distance.
  local function rejectReason(p)
    local dx, dy, dz = p.x - pos.x, p.y - pos.y, p.z - handZ
    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
    if p.z - pos.z < cfg.minAnchorHeight then
      return string.format("too low (%.1fm above feet)", p.z - pos.z), dist
    end
    if math.sqrt(dx * dx + dy * dy) < cfg.minAnchorHorizontal then return "straight overhead", dist end
    if dist < cfg.minAnchorDistance then return string.format("too close (%.1fm)", dist), dist end
    return nil, dist
  end

  -- Camera basis for the off-axis rays, in world space (x east, y north, z up): right = f x up,
  -- flattened (facing +y gives +x); camUp = right x f (facing +y level gives +z).
  local rx, ry = f.y, -f.x
  local rlen = math.sqrt(rx * rx + ry * ry)
  if rlen < 1e-4 then rx, ry = 1.0, 0.0 else rx, ry = rx / rlen, ry / rlen end
  local ux, uy, uz = ry * f.z, -rx * f.z, rx * f.y - ry * f.x
  local t = math.rad(math.max(0.0, cfg.aimToleranceDeg))
  local c, sn = math.cos(t), math.sin(t)
  local rays = {
    { "centre", f.x, f.y, f.z },
    { "up",    f.x * c + ux * sn, f.y * c + uy * sn, f.z * c + uz * sn },
    { "left",  f.x * c - rx * sn, f.y * c - ry * sn, f.z * c },
    { "right", f.x * c + rx * sn, f.y * c + ry * sn, f.z * c },
    { "down",  f.x * c - ux * sn, f.y * c - uy * sn, f.z * c - uz * sn },
  }
  local count = (t > 0.0) and #rays or 1

  local firstMiss = nil
  for i = 1, count do
    local ray = rays[i]
    local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(eye,
      Vector4.new(ray[2], ray[3], ray[4], 0.0), cfg.AnchorMaxDistance)
    if hit then
      local why, dist = rejectReason(hitPos)
      if why == nil then
        -- Nudge the anchor out of the surface so the rope end never sits inside geometry.
        local anchor = vec4(hitPos.x + hitNormal.x * 0.1, hitPos.y + hitNormal.y * 0.1,
          hitPos.z + hitNormal.z * 0.1)
        return anchor, hitNormal, string.format("%s ray: anchor %.1fm away, %.1fm up",
          ray[1], dist, anchor.z - pos.z), "aimed"
      end
      firstMiss = firstMiss or (ray[1] .. " ray hit " .. why)
    end
  end
  local aimMiss = firstMiss or string.format("nothing within %.0fm along the aim", cfg.AnchorMaxDistance)
  if not cfg.assistEnabled then return nil, nil, aimMiss, "miss" end

  -- Auto-anchor assist (C2WS-T34). Travel heading (hx, hy): V's horizontal carry/swing velocity
  -- (the estimate when not carrying), else the flat look heading when she is nearly stationary.
  local sw = WebSlinger.swing
  local v = (sw.carry and sw.vel) or sw.estVel
  local hx, hy = 0.0, 0.0
  local vlen = 0.0
  if v ~= nil then
    hx, hy = v.x, v.y
    vlen = math.sqrt(hx * hx + hy * hy)
  end
  if vlen >= cfg.assistMinTravelSpeed then
    hx, hy = hx / vlen, hy / vlen
  else
    hx, hy = WebSlinger.AimHeading(player, false)
  end

  -- Each ray: rotate the heading by yaw offset a about +z (a > 0 turns left, counter-clockwise seen
  -- from above: (hx cos a - hy sin a, hx sin a + hy cos a)), then lift it by pitch p:
  -- dir = (cos p * yawed, sin p), already unit length since the yawed heading is unit and flat.
  -- E.g. heading +y, a = 0, p = 45: dir = (0, 0.707, 0.707), up and ahead.
  local best, bestNormal, bestScore, bestAhead = nil, nil, -math.huge, 0.0
  local rays, hits = 0, 0
  for _, yawDeg in ipairs(cfg.assistYawDeg) do
    local a = math.rad(yawDeg)
    local ca, sa = math.cos(a), math.sin(a)
    local yx, yy = hx * ca - hy * sa, hx * sa + hy * ca
    for _, pitchDeg in ipairs(cfg.assistPitchDeg) do
      local p = math.rad(pitchDeg)
      local cp, sp = math.cos(p), math.sin(p)
      rays = rays + 1
      local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(eye,
        Vector4.new(cp * yx, cp * yy, sp, 0.0), cfg.AnchorMaxDistance)
      if hit then
        hits = hits + 1
        -- ahead: how far the hit lies along the travel heading (flat); must be in front of V.
        local ahead = (hitPos.x - pos.x) * hx + (hitPos.y - pos.y) * hy
        if rejectReason(hitPos) == nil and ahead > 0.0 then
          -- Same weighting as the pre-C2WS-T30 cone search: on-heading, high, long forward arc.
          local score = ca * 8.0 + (hitPos.z - pos.z) * 0.5 + math.min(ahead, 25.0) * 0.4
          if score > bestScore then
            best, bestNormal, bestScore, bestAhead = hitPos, hitNormal, score, ahead
          end
        end
      end
    end
  end

  if best == nil then
    -- Truly open sky (or nothing sane in range): the tap misses; there is no invisible sky web.
    return nil, nil, string.format("%s; assist: %d rays, %d hits, none qualified", aimMiss, rays, hits), "miss"
  end
  local anchor = vec4(best.x + bestNormal.x * 0.1, best.y + bestNormal.y * 0.1, best.z + bestNormal.z * 0.1)
  return anchor, bestNormal, string.format("anchor %.1fm ahead, %.1fm up, %d/%d rays hit (aim: %s)",
    bestAhead, anchor.z - pos.z, hits, rays, aimMiss), "assist"
end

--- The anchor's tunables in the settings window.
function Anchor.DrawOverlay()
  local cfg = WebSlinger.sling
  cfg.AnchorMaxDistance = ImGui.SliderFloat("Anchor max distance", cfg.AnchorMaxDistance, 10.0, 100.0)
  cfg.aimToleranceDeg = ImGui.SliderFloat("Aim tolerance (deg)", cfg.aimToleranceDeg, 0.0, 5.0)
end

--- Puts FindAnchor on the mod object.
function Anchor.Install(mod)
  WebSlinger = mod
  mod.FindAnchor = Anchor.FindAnchor
end

return Anchor

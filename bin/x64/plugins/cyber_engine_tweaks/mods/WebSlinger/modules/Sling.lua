-- Sling: the web-swing (moved out of init.lua by C2WS-T84). The rope-constrained pendulum with its
-- post-release momentum carry and velocity estimate (C2WS-T6), a jump tap that shoots at the
-- crosshair with a propel-then-elastic attach and another that lets go (C2WS-T30), the swing that
-- keeps its speed (C2WS-T32), the ground skim (C2WS-T33) and the timed boost (C2WS-T35). Where the
-- web attaches is modules/Anchor.lua. Install(mod) puts IsGrappling, the sling tunables, the live
-- swing state, AimHeading, UpdateGrapplePhysics, StopGrapple, TryJumpSling and TapReleaseSling on
-- the mod object and sets SLINGING's hooks.

local VecMath = require("modules/VecMath")
local PlayerGlue = require("modules/PlayerGlue")
local Raycast = require("modules/Raycast")
local States = require("modules/StateMachine").States
local vec4 = VecMath.vec4
local isGrounded = Raycast.IsGrounded

local Sling = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by Sling.Install

-- The swing's flag, tunables and live state. Install puts each on the mod object.
local fields = {
  -- Web-sling (C2WS-T6). True exactly while a rope is attached and the state is SLINGING.
  IsGrappling = false,

  -- Web-sling tunables. All distances in metres, times in seconds, accelerations in m/s^2.
  sling = {
    AnchorMaxDistance = 45.0,   -- how far the aim ray reaches
    -- Direct aim (C2WS-T30): the anchor is wherever the camera-forward ray hits, if it passes these.
    minAnchorHeight = 2.0,      -- anchor must sit at least this far above V's feet (no ground at her feet)
    minAnchorHorizontal = 1.5,  -- reject anchors almost straight overhead (no swing room)
    minAnchorDistance = 5.0,    -- reject anchors this close to V's hand (nothing to swing on)
    aimToleranceDeg = 2.0,      -- if the centre ray whiffs, retry this far off-axis (up/left/right/down)
    -- Auto-anchor fallback (C2WS-T34): only when every aimed ray misses, fan rays above and ahead
    -- along V's travel direction and take the best-scoring hit. Open sky with nothing in range still misses.
    assistEnabled = true,
    assistYawDeg = { 0, -20, 20, -40, 40 },  -- yaw offsets from the travel heading
    assistPitchDeg = { 30, 45, 60, 70 },     -- elevation above horizontal
    assistMinTravelSpeed = 3.0,  -- horizontal m/s below which the look heading stands in for travel
    eyeHeight = 1.7,            -- aim ray starts this far above V's feet (first-person camera estimate)
    handHeight = 1.5,           -- rope attaches to V this far above her feet
    -- Propel-then-elastic attach (C2WS-T30): a quick tug toward the anchor, then the pendulum takes
    -- over at a fixed rope length (C2WS-T32; see docs/DESIGN.md for the take-up math).
    AttachPropelSpeed = 12.0,   -- speed (m/s) toward the anchor V is guaranteed on attach
    PropelDuration = 0.25,      -- seconds the rope shortens to follow her in before the swing settles
    PropelMinRopeFraction = 0.75, -- the tug never takes the rope below this fraction of its start length
    gravity = 9.81 * 1.6,       -- swing gravity; a bit heavier than real for a snappier arc
    damping = 0.02,             -- fraction of velocity bled per second, only above dampingFloorSpeed
    dampingFloorSpeed = 30.0,   -- damping is a brake near maxSpeed: it never bleeds speed below this
    minRopeLength = 6.0,        -- neither the propel nor the ground skim shortens the rope below this
    -- Speed through the bottom (C2WS-T32): a small tangential push along V's swing direction while
    -- the rope is within BottomPumpWindowDeg of straight down, strongest at the very bottom.
    BottomPumpAccel = 2.5,      -- m/s^2 at the bottom of the arc, fading linearly to 0 at the window edge
    BottomPumpWindowDeg = 30.0, -- half-width of the bottom window (rope angle from vertical)
    -- Ground skim (C2WS-T33, Spider-Man 2): if the bottom of the arc would put V's feet lower than
    -- GroundClearance above the ground under her, the rope shortens (at SkimShortenRate, keeping her
    -- tangential speed) until it doesn't. A ground touch mid-swing slides her along it; only one
    -- with less than SkimMinSpeed left along the surface still lands.
    GroundClearance = 1.0,      -- metres the arc's low point (V's feet) is kept above the ground
    SkimShortenRate = 12.0,     -- m/s the rope may shorten to keep that clearance
    SkimMinSpeed = 6.0,         -- along-ground speed (m/s) below which a ground touch still lands
    -- Timed swing boost (C2WS-T35, Spider-Man 2): a jump tap with V's hand within BoostWindowDeg of
    -- straight below the anchor lets go with extra forward speed; anywhere else it is a plain release.
    BoostWindowDeg = 30.0,      -- tap counts as "at the bottom" within this angle of straight down
    BoostSpeed = 8.0,           -- horizontal speed (m/s) added on a boosted release (clamped to maxSpeed)
    BoostLift = 5.0,            -- vertical speed floor (m/s) on a boosted release, so the exit clears the ground
    BoostSteerBlend = 0.5,      -- exit heading: 0 = swing's own horizontal direction, 1 = look heading
    steerAccel = 6.0,           -- tangential push toward the camera's heading while swinging
    anchorReachDistance = 2.5,  -- reaching this close to the anchor ends the swing
    maxSwingTime = 8.0,         -- safety cap on a single swing
    maxSpeed = 40.0,            -- velocity clamp while swinging/carrying
    launchSpeed = 5.0,          -- upward hop (m/s) when firing from the ground
    carryMaxTime = 4.0,         -- momentum carry after release hands back to native physics after this
  },

  -- Live web-sling state. Written only by the onUpdate tick (and SetState hooks).
  swing = {
    anchor = nil,        -- Vector4 world anchor point while attached
    anchorNormal = nil,   -- surface normal at the anchor
    ropeLength = 0.0,
    pos = nil,            -- simulated feet position (Vector4) while attached or carrying
    vel = nil,            -- simulated velocity { x, y, z } while attached or carrying
    time = 0.0,           -- seconds on the current rope
    propelling = false,   -- true during the attach yank, before the elastic swing settles (C2WS-T30)
    carry = false,       -- true while post-release momentum is still being integrated
    carryTime = 0.0,
    lastPos = nil,        -- V's position last tick, for the velocity estimate below
    estVel = { x = 0.0, y = 0.0, z = 0.0 },  -- smoothed velocity of V from position deltas
    lastSearch = "(none yet)",  -- one-line result of the last aimed shot, for the panel
    lastShotPath = "none",      -- "aimed", "assist" or "miss": which FindAnchor path the last tap took (C2WS-T34)
    attachCount = 0,
    tapReleaseCount = 0,  -- swings let go with a jump tap (C2WS-T30), for the panel
    boostCount = 0,       -- tap releases inside the bottom window that got the boost (C2WS-T35)
    lastTapAngle = nil,   -- last tap release: hand angle from straight below the anchor (deg)
    lastTapSpeedBefore = nil, -- ... and V's speed (m/s) just before and just after it
    lastTapSpeedAfter = nil,
    -- Ground skim (C2WS-T33), for the panel.
    skimLowZ = nil,       -- predicted feet height at the bottom of the current arc (world z)
    skimGroundZ = nil,    -- ground height under V from the downward probe (nil = nothing in reach)
    skimmedThisSwing = false,  -- the rope was shortened for clearance on the current swing
    skimCount = 0,        -- swings whose rope was shortened to clear the ground
    groundSlideCount = 0, -- mid-swing ground touches that slid instead of landing
  },
}

-- ---------------------------------------------------------------------------------------------
-- Web-sling (C2WS-T6)
--
-- A fully custom parallel state, not the native PlayerPuppet grapple (see docs/DESIGN.md for why).
-- V's feet position and velocity are simulated here as a point mass on a rope that can only go
-- slack, never stretch (a pendulum), and written back with the teleportation facility each tick.
-- ---------------------------------------------------------------------------------------------

local function swingSpeed(v)
  return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

local function clampSpeed(v, maxSpeed)
  local speed = swingSpeed(v)
  if speed > maxSpeed then
    local k = maxSpeed / speed
    v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
  end
end

-- Damping as a safety brake only (C2WS-T32): bleeds cfg.damping of the speed per second, but never
-- takes V below cfg.dampingFloorSpeed, so a swing at cruising speed is never slowed by it.
local function applyDamping(v, cfg, dt)
  local speed = swingSpeed(v)
  local floor = cfg.dampingFloorSpeed or 0.0
  if speed <= floor or speed < 1e-4 then return end
  local target = math.max(floor, speed * math.max(0.0, 1.0 - cfg.damping * dt))
  local k = target / speed
  v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
end

-- Writes V's position. Keeps her current yaw so mouse look is never fought (C2WS-T82: PlayerGlue).
local placeV = PlayerGlue.Teleport

-- Flat unit heading the player is "roughly aiming" along: the camera's look direction, nudged
-- toward V's horizontal travel direction when she is moving fast enough for that to mean anything.
local function aimHeading(player, blendWithVelocity)
  local look = PlayerGlue.LookForward(player)

  local hx, hy = look.x, look.y
  local hlen = math.sqrt(hx * hx + hy * hy)
  if hlen < 1e-4 then
    local fwd = PlayerGlue.Facing(player)
    hx, hy, hlen = fwd.x, fwd.y, math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
    if hlen < 1e-4 then return 0.0, 1.0 end
  end
  hx, hy = hx / hlen, hy / hlen

  if blendWithVelocity then
    local v = WebSlinger.swing.carry and WebSlinger.swing.vel or WebSlinger.swing.estVel
    local vlen = math.sqrt(v.x * v.x + v.y * v.y)
    if vlen > 4.0 then
      local bx, by = hx + 0.5 * v.x / vlen, hy + 0.5 * v.y / vlen
      local blen = math.sqrt(bx * bx + by * by)
      if blen > 1e-4 then hx, hy = bx / blen, by / blen end
    end
  end
  return hx, hy
end

-- Moves the simulated body from swing.pos to (nx, ny, nz) without passing through world geometry.
-- A walkable surface in the way lands V (returns true); a wall slides her along it and removes
-- the velocity component driving into it. With skimMinSpeed (a swing, C2WS-T33) a walkable surface
-- gets the wall treatment too, as long as at least skimMinSpeed is left along it once the velocity
-- into it is removed: V is set down on it and keeps going (second return true). Slower than that, or
-- with no skimMinSpeed (the post-release carry), she lands.
local function moveWithCollision(s, nx, ny, nz, skimMinSpeed)
  local from = vec4(s.pos.x, s.pos.y, s.pos.z + 0.9)
  -- Direction matches V's real per-tick displacement (origin only is raised to chest height);
  -- deriving it from the raised origin toward the unraised target skewed the probe steeply
  -- downward on near-flat ticks, which could false-trigger a "landed" hit on sloped ground
  -- well below an actual mid-swing V.
  local dx, dy, dz = nx - s.pos.x, ny - s.pos.y, nz - s.pos.z
  local len = math.sqrt(dx * dx + dy * dy + dz * dz)
  if len > 1e-3 then
    local hit, hitPos, hitNormal = WebSlinger.ExecuteSmartRaycast(from, Vector4.new(dx, dy, dz, 0.0), len + 0.1)
    if hit then
      if hitNormal.z > 0.6 and s.vel.z <= 0.0 then
        if skimMinSpeed ~= nil then
          local v = s.vel
          local into = math.min(0.0, v.x * hitNormal.x + v.y * hitNormal.y + v.z * hitNormal.z)
          local tx, ty, tz = v.x - into * hitNormal.x, v.y - into * hitNormal.y, v.z - into * hitNormal.z
          if math.sqrt(tx * tx + ty * ty + tz * tz) >= skimMinSpeed then
            -- Skim: feet on the surface (lifted a hair along its normal), velocity along it kept.
            v.x, v.y, v.z = tx, ty, tz
            s.pos = vec4(hitPos.x + hitNormal.x * 0.05, hitPos.y + hitNormal.y * 0.05,
              hitPos.z + hitNormal.z * 0.05)
            return false, true
          end
        end
        s.pos = vec4(hitPos.x, hitPos.y, hitPos.z)
        return true, false
      end
      local v = s.vel
      local into = v.x * hitNormal.x + v.y * hitNormal.y + v.z * hitNormal.z
      if into < 0.0 then
        v.x, v.y, v.z = v.x - into * hitNormal.x, v.y - into * hitNormal.y, v.z - into * hitNormal.z
      end
      if hitNormal.z < -0.3 then
        -- Ceiling / overhang underside: the target is above the surface the chest ray hit, and
        -- keeping nz would carry V straight through it. Hold the chest 0.45 below that plane.
        local d = (nx - hitPos.x) * hitNormal.x + (ny - hitPos.y) * hitNormal.y
          + (nz + 0.9 - hitPos.z) * hitNormal.z
        if d < 0.45 then nz = nz + hitNormal.z * (0.45 - d) end
      end
      nx, ny = hitPos.x + hitNormal.x * 0.45, hitPos.y + hitNormal.y * 0.45
    end
  end
  s.pos = vec4(nx, ny, nz)
  return false, false
end

-- Lets go of the rope. carry = true keeps V's swing velocity integrating after release (momentum
-- carry); false hands straight back to native physics (landed, disabled, no player).
local function releaseSling(reason, carry)
  local s = WebSlinger.swing
  s.releaseCarry = carry
  s.lastRelease = reason
  WebSlinger.SetState(States.NONE)
end

--- Advances the swing by deltaTime seconds: gravity, steering, the bottom-of-arc pump, damping
-- (brake only), the ground skim, the rope constraint (pendulum), collision, then writes V's
-- position. Runs every onUpdate tick while WebSlinger.IsGrappling. During the attach propel phase
-- (C2WS-T30, swing.propelling) the rope also shortens to follow V in as she is tugged toward the
-- anchor, so it never goes slack; the phase ends after sling.PropelDuration or once the rope is down
-- to max(minRopeLength, PropelMinRopeFraction x its start length), whichever comes first, and the
-- leftover inward speed is dropped there (the web "catches") so the pendulum starts on a taut rope,
-- never slower than V attached (C2WS-T32). After that the rope keeps its length (only the ground
-- skim shortens it) and the pendulum keeps its speed: see docs/DESIGN.md. Ends the swing
-- (SetState NONE) on reaching the anchor, landing, or the safety time cap; letting go otherwise is only ever a jump tap.
function Sling.UpdateGrapplePhysics(deltaTime)
  local s, cfg = WebSlinger.swing, WebSlinger.sling
  local player = Game.GetPlayer()
  if player == nil or s.anchor == nil or s.pos == nil then
    releaseSling("lost player or anchor", false)
    return
  end

  local dt = deltaTime
  local v, a, hand = s.vel, s.anchor, cfg.handHeight
  s.time = s.time + dt

  -- Gravity.
  v.z = v.z - cfg.gravity * dt

  -- Steering: push along the camera heading, minus its component along the rope, so the push only
  -- ever swings V around the anchor and never stretches or slackens the rope by itself.
  local rx, ry, rz = a.x - s.pos.x, a.y - s.pos.y, a.z - (s.pos.z + hand)
  local rlen = math.sqrt(rx * rx + ry * ry + rz * rz)
  local ux, uy, uz = 0.0, 0.0, 1.0
  if rlen > 1e-4 then
    ux, uy, uz = rx / rlen, ry / rlen, rz / rlen
    local hx, hy = aimHeading(player, false)
    local along = hx * ux + hy * uy
    local tx, ty, tz = hx - along * ux, hy - along * uy, -along * uz
    v.x = v.x + tx * cfg.steerAccel * dt
    v.y = v.y + ty * cfg.steerAccel * dt
    v.z = v.z + tz * cfg.steerAccel * dt

    -- Bottom pump (C2WS-T32): within BottomPumpWindowDeg of the bottom of the arc (u = hand ->
    -- anchor, so uz = cos(rope angle from vertical) with the anchor overhead), push V along her own
    -- tangential velocity, fading linearly from BottomPumpAccel at the very bottom to 0 at the
    -- window edge. Tangential only, so it never stretches or slackens the rope.
    local window = cfg.BottomPumpWindowDeg or 0.0
    if not s.propelling and (cfg.BottomPumpAccel or 0.0) > 0.0 and window > 0.0 and uz > 0.0 then
      local angle = math.deg(math.acos(math.min(1.0, uz)))
      if angle < window then
        local radial = v.x * ux + v.y * uy + v.z * uz
        local px, py, pz = v.x - radial * ux, v.y - radial * uy, v.z - radial * uz
        local plen = math.sqrt(px * px + py * py + pz * pz)
        if plen > 1.0 then
          local push = cfg.BottomPumpAccel * (1.0 - angle / window) * dt / plen
          v.x, v.y, v.z = v.x + px * push, v.y + py * push, v.z + pz * push
        end
      end
    end
  end

  applyDamping(v, cfg, dt)
  clampSpeed(v, cfg.maxSpeed)

  -- Speed the swing should keep through this tick's rope projection (C2WS-T32): on a taut rope,
  -- V's speed with only the outward radial part removed at the current position. The projection
  -- below drops the radial part at the new position as well, which also removes the ~|v|^2 dt / L
  -- the velocity picks up just from the rope direction turning during the step, an O(dt) energy
  -- leak (about 1-5 %/s at cruising speed on a 10-20 m rope); restoring this speed afterwards
  -- cancels that leak while gravity's along-the-arc work stays in.
  local keepSpeed = nil
  if not s.propelling and rlen > 1e-4 and rlen >= s.ropeLength - 0.05 then
    local outward = -(v.x * ux + v.y * uy + v.z * uz)
    if outward > 0.0 then
      local tx, ty, tz = v.x + outward * ux, v.y + outward * uy, v.z + outward * uz
      keepSpeed = math.sqrt(tx * tx + ty * ty + tz * tz)
    else
      keepSpeed = swingSpeed(v)
    end
  end

  -- Ground skim (C2WS-T33): the bottom of this pendulum is straight below the anchor, one rope length
  -- down, and V's feet hang handHeight under the hand, so the arc's lowest feet height is
  -- lowZ = anchor.z - ropeLength - handHeight (world z up). Probe straight down from V's chest for the
  -- ground; if lowZ < groundZ + GroundClearance, shorten the rope toward
  -- anchor.z - handHeight - (groundZ + GroundClearance), the length whose low point sits exactly at
  -- the clearance (never below minRopeLength, at most SkimShortenRate x dt per tick, never longer).
  -- E.g. anchor at z 14, ground at z 0, rope 14 m: lowZ = 14 - 14 - 1.5 = -1.5, under the 1.0 m
  -- clearance, so the rope heads for 14 - 1.5 - 1.0 = 11.5 m. This runs after keepSpeed was recorded,
  -- so the projection below pulls V in by the shortening and keepSpeed then restores her
  -- speed, so the shortening itself costs no tangential speed. The probe only reaches as far as a
  -- ground that would matter (down to lowZ - GroundClearance).
  if not s.propelling then
    local clearance = cfg.GroundClearance or 0.0
    local lowZ = a.z - s.ropeLength - hand
    local originZ = s.pos.z + 0.9
    local reach = math.min(originZ - (lowZ - clearance) + 0.1, 100.0)
    local groundZ = nil
    if reach > 0.0 then
      local hit, hitPos = WebSlinger.ExecuteSmartRaycast(vec4(s.pos.x, s.pos.y, originZ),
        Vector4.new(0.0, 0.0, -1.0, 0.0), reach)
      if hit then groundZ = hitPos.z end
    end
    s.skimLowZ, s.skimGroundZ = lowZ, groundZ
    if groundZ ~= nil and lowZ < groundZ + clearance - 0.01 then
      local target = math.max(cfg.minRopeLength, a.z - hand - (groundZ + clearance))
      if target < s.ropeLength then
        local rate = cfg.SkimShortenRate or 0.0
        local shortened = (rate > 0.0) and math.max(target, s.ropeLength - rate * dt) or target
        if shortened < s.ropeLength then
          s.ropeLength = shortened
          if not s.skimmedThisSwing then
            s.skimmedThisSwing = true
            s.skimCount = s.skimCount + 1
          end
        end
      end
    end
  end

  -- Integrate, then enforce the rope: if the hand point ends up beyond rope length, put it back on
  -- the sphere around the anchor and drop the outward radial velocity. This is what turns a fall
  -- into a pendulum arc instead of a straight pull to the anchor.
  local nx, ny, nz = s.pos.x + v.x * dt, s.pos.y + v.y * dt, s.pos.z + v.z * dt
  local ox, oy, oz = nx - a.x, ny - a.y, (nz + hand) - a.z
  local dist = math.sqrt(ox * ox + oy * oy + oz * oz)
  if dist > s.ropeLength and dist > 1e-4 then
    local ex, ey, ez = ox / dist, oy / dist, oz / dist
    nx, ny, nz = a.x + ex * s.ropeLength, a.y + ey * s.ropeLength, a.z + ez * s.ropeLength - hand
    local radial = v.x * ex + v.y * ey + v.z * ez
    if radial > 0.0 then
      v.x, v.y, v.z = v.x - radial * ex, v.y - radial * ey, v.z - radial * ez
    end
    if keepSpeed ~= nil then
      local now = swingSpeed(v)
      if now > 1e-4 and now < keepSpeed then
        local k = keepSpeed / now
        v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
      end
    end
    dist = s.ropeLength
  end

  if s.propelling then
    -- Propel phase (C2WS-T30): the attach impulse carries V inward (dist < ropeLength), so take up
    -- the slack. ox/oy/oz point from the anchor out to her hand at the new position.
    if dist < s.ropeLength then s.ropeLength = math.max(dist, 1e-3) end
    local propelFloor = math.max(cfg.minRopeLength, s.propelMinRope or 0.0)
    if s.time >= cfg.PropelDuration or s.ropeLength <= propelFloor then
      s.propelling = false
      -- Recompute the length: if the constraint above projected V, ox/oy/oz are pre-projection
      -- (same direction, longer than dist).
      local olen = math.sqrt(ox * ox + oy * oy + oz * oz)
      if olen > 1e-4 then
        local ex, ey, ez = ox / olen, oy / olen, oz / olen
        local radial = v.x * ex + v.y * ey + v.z * ez
        if radial < 0.0 then
          -- Still moving inward: the web catches here, so drop that and keep the tangential part.
          v.x, v.y, v.z = v.x - radial * ex, v.y - radial * ey, v.z - radial * ez
        end
        -- Momentum floor (C2WS-T32): the swing never starts slower than V attached, so a re-sling
        -- keeps the carried speed (the tug's own inward speed is spent taking up the rope, not
        -- added on top). Too little tangential motion to scale: lay the missing speed along the
        -- camera heading's tangent instead.
        local want = math.min(s.attachSpeed or 0.0, cfg.maxSpeed)
        local now = swingSpeed(v)
        if now < want then
          if now > 0.5 then
            local k = want / now
            v.x, v.y, v.z = v.x * k, v.y * k, v.z * k
          else
            local hx, hy = aimHeading(player, false)
            local along = hx * ex + hy * ey
            local tx, ty, tz = hx - along * ex, hy - along * ey, -along * ez
            local tlen = math.sqrt(tx * tx + ty * ty + tz * tz)
            if tlen > 1e-4 then
              local add = (want - now) / tlen
              v.x, v.y, v.z = v.x + tx * add, v.y + ty * add, v.z + tz * add
            end
          end
        end
      end
    end
  end

  -- A ground touch with SkimMinSpeed left along it slides instead of landing (C2WS-T33).
  local landed, slid = moveWithCollision(s, nx, ny, nz, cfg.SkimMinSpeed or 0.0)
  if slid then s.groundSlideCount = s.groundSlideCount + 1 end
  placeV(player, s.pos)
  s.lastPos = vec4(s.pos.x, s.pos.y, s.pos.z)
  -- Keep the velocity estimate current through the swing (C2WS-T12): trackVelocity does not run
  -- while SLINGING, so without this a no-carry release (landed, wall impact) left the pre-swing
  -- estimate behind to seed the next swing, or a wall-run's measured-speed drop-off check.
  s.estVel = { x = v.x, y = v.y, z = v.z }

  if landed then
    releaseSling("landed", false)
  elseif dist <= cfg.anchorReachDistance then
    releaseSling("reached anchor", true)
  elseif s.time >= cfg.maxSwingTime then
    releaseSling("swing time cap", true)
  end
end

-- Fires the rope at the aimed point (FindAnchor) and gives V the propel impulse toward it
-- (C2WS-T30). On a full aim miss FindAnchor's auto-anchor assist (C2WS-T34) may supply a point
-- above and ahead instead. Soft-fails (returns false, no state change) when neither finds anything
-- usable, so V just keeps falling normally.
local function tryAttach(player)
  local s, cfg = WebSlinger.swing, WebSlinger.sling
  local anchor, normal, info, path = WebSlinger.FindAnchor(player)
  s.lastShotPath = path or "miss"
  s.lastSearch = s.lastShotPath .. ": " .. tostring(info)
  if anchor == nil then return false end

  local pos = player:GetWorldPosition()
  local seed = s.carry and s.vel or s.estVel
  s.vel = { x = seed.x, y = seed.y, z = seed.z }
  s.pos = vec4(pos.x, pos.y, pos.z)
  if isGrounded(pos) and s.vel.z < cfg.launchSpeed then
    -- Firing from the ground: hop off it so the swing starts instead of grinding along the floor.
    s.vel.z = cfg.launchSpeed
  end
  s.carry = false
  -- Speed V attached with (carry velocity on a re-sling): the swing never starts slower (C2WS-T32).
  s.attachSpeed = swingSpeed(s.vel)
  s.anchor, s.anchorNormal = anchor, normal
  -- d = anchor - hand (world space, metres): points from V's hand to the anchor.
  local dx, dy, dz = anchor.x - pos.x, anchor.y - pos.y, anchor.z - (pos.z + cfg.handHeight)
  s.ropeLength = math.sqrt(dx * dx + dy * dy + dz * dz)

  -- Propel impulse: raise V's speed toward the anchor (along the unit d) to at least
  -- AttachPropelSpeed, keeping her sideways momentum; speed already heading in faster is kept as is.
  -- Seed speed pointing away from the anchor is cancelled by the same top-up.
  if s.ropeLength > 1e-4 then
    local ux, uy, uz = dx / s.ropeLength, dy / s.ropeLength, dz / s.ropeLength
    local toward = s.vel.x * ux + s.vel.y * uy + s.vel.z * uz
    if toward < cfg.AttachPropelSpeed then
      local add = cfg.AttachPropelSpeed - toward
      s.vel.x, s.vel.y, s.vel.z = s.vel.x + ux * add, s.vel.y + uy * add, s.vel.z + uz * add
    end
    clampSpeed(s.vel, cfg.maxSpeed)
  end
  s.propelMinRope = s.ropeLength * (cfg.PropelMinRopeFraction or 0.0)
  s.propelling = cfg.PropelDuration > 0.0
  s.skimmedThisSwing, s.skimLowZ, s.skimGroundZ = false, nil, nil
  s.time = 0.0
  s.attachCount = s.attachCount + 1
  WebSlinger.SetState(States.SLINGING)
  return true
end

-- Post-release momentum carry: keeps integrating V's release velocity under gravity (no rope) so
-- the swing's speed carries into the fall instead of being zeroed, until she lands, re-attaches,
-- or carryMaxTime passes and native physics takes over.
local function carryTick(player, dt)
  local s, cfg = WebSlinger.swing, WebSlinger.sling
  s.carryTime = s.carryTime + dt
  local v = s.vel
  v.z = v.z - cfg.gravity * dt
  applyDamping(v, cfg, dt)
  clampSpeed(v, cfg.maxSpeed)

  local landed = moveWithCollision(s, s.pos.x + v.x * dt, s.pos.y + v.y * dt, s.pos.z + v.z * dt)
  placeV(player, s.pos)
  s.lastPos = vec4(s.pos.x, s.pos.y, s.pos.z)
  s.estVel = { x = v.x, y = v.y, z = v.z }
  if landed or s.carryTime >= cfg.carryMaxTime then
    s.carry = false
  end
end

-- Smoothed estimate of V's velocity from position deltas, used to seed a swing with the speed she
-- already has. Ignores jumps too large to be movement (fast travel, teleports, loading).
local function trackVelocity(player, dt)
  local s = WebSlinger.swing
  local pos = player:GetWorldPosition()
  if s.lastPos ~= nil and dt > 1e-4 then
    local vx = (pos.x - s.lastPos.x) / dt
    local vy = (pos.y - s.lastPos.y) / dt
    local vz = (pos.z - s.lastPos.z) / dt
    if vx * vx + vy * vy + vz * vz < 80.0 * 80.0 then
      local e = s.estVel
      e.x, e.y, e.z = e.x + (vx - e.x) * 0.3, e.y + (vy - e.y) * 0.3, e.z + (vz - e.z) * 0.3
    else
      s.estVel = { x = 0.0, y = 0.0, z = 0.0 }
    end
  end
  s.lastPos = vec4(pos.x, pos.y, pos.z)
end

--- Lets go of the rope with no momentum carry (the next mechanic owns V's movement from here).
-- Leaves the state machine in NONE.
function Sling.StopGrapple(reason)
  if WebSlinger.state == States.SLINGING then
    releaseSling(reason or "StopGrapple", false)
  end
  WebSlinger.swing.carry = false
end

--- Tap-to-shoot web (C2WS-T22, direct aim since C2WS-T30): called when jump is tapped in NONE and
-- neither manual wall probe found a wall. If V is airborne, fires the web at exactly where the
-- crosshair points (tryAttach -> FindAnchor), applies the propel impulse toward it and enters
-- SLINGING. Grounded presses are left alone (the plain game jump). Nothing usable under the
-- crosshair is a soft fail: nothing changes and the press stays the game's own jump. Returns true
-- if a swing started.
function Sling.TryJumpSling()
  if WebSlinger.state ~= States.NONE then return false end
  local player = Game.GetPlayer()
  if player == nil then return false end
  if isGrounded(player:GetWorldPosition()) then return false end
  local s = WebSlinger.swing
  if not tryAttach(player) then
    print("[WebSlinger] jump-sling: " .. tostring(s.lastSearch))
    return false
  end
  print("[WebSlinger] jump-sling: attached (" .. tostring(s.lastSearch) .. ")")
  return true
end

--- Jump tap while SLINGING (C2WS-T30 release + C2WS-T35 timed boost). Always lets go of the web with
-- momentum carry. If V's hand point is within sling.BoostWindowDeg of straight below the anchor, the
-- release is boosted first (Spider-Man 2's swing jump); anywhere else s.vel is left exactly as is,
-- which is C2WS-T30's plain release. Returns true if the release was boosted.
--
-- Angle from bottom (world z up): h = hand - anchor with
-- hand = feet + handHeight, and straight below the anchor is (0, 0, -1), so
-- cos(angle) = h . (0, 0, -1) / |h| = -h.z / |h|.
--
-- Boost vector: let vh = (v.x, v.y) with length hs. The exit heading d is vh / hs (or the look
-- heading if V has under 0.5 m/s horizontally) blended toward the flat look heading L by
-- BoostSteerBlend b: d = normalize((1 - b) * vh / hs + b * L), falling back to L if those cancel.
-- Vertical speed becomes vz = max(v.z, BoostLift). Horizontal speed becomes
-- H = min(hs + BoostSpeed, sqrt(maxSpeed^2 - vz^2)), never below hs, so the whole exit vector stays
-- within maxSpeed without trading horizontal speed for the lift. New velocity = (d.x H, d.y H, vz),
-- then clampSpeed as a final guard. E.g. bottom of the arc at 20 m/s horizontal, v.z ~ 0: exit is
-- 28 m/s horizontal + 5 m/s up (|v| ~ 28.4 m/s), under the 40 m/s cap.
function Sling.TapReleaseSling()
  local s, cfg = WebSlinger.swing, WebSlinger.sling
  s.tapReleaseCount = s.tapReleaseCount + 1
  local a, v = s.anchor, s.vel
  local player = Game.GetPlayer()
  local angle = nil
  if a ~= nil and s.pos ~= nil and v ~= nil then
    local hx, hy, hz = s.pos.x - a.x, s.pos.y - a.y, (s.pos.z + cfg.handHeight) - a.z
    local hlen = math.sqrt(hx * hx + hy * hy + hz * hz)
    if hlen > 1e-4 then
      angle = math.deg(math.acos(math.max(-1.0, math.min(1.0, -hz / hlen))))
    end
  end
  local before = (v ~= nil) and swingSpeed(v) or 0.0
  s.lastTapAngle, s.lastTapSpeedBefore, s.lastTapSpeedAfter = angle, before, before

  if angle == nil or player == nil or angle > (cfg.BoostWindowDeg or 0.0) then
    releaseSling(angle ~= nil and string.format("tap released (%.0f deg from bottom, %.1f m/s)", angle, before)
      or "tap released", true)
    return false
  end

  local lx, ly = aimHeading(player, false)
  local hs = math.sqrt(v.x * v.x + v.y * v.y)
  local sx, sy = lx, ly
  if hs > 0.5 then sx, sy = v.x / hs, v.y / hs end
  local b = math.max(0.0, math.min(1.0, cfg.BoostSteerBlend or 0.0))
  local dx, dy = (1.0 - b) * sx + b * lx, (1.0 - b) * sy + b * ly
  local dlen = math.sqrt(dx * dx + dy * dy)
  if dlen > 1e-3 then dx, dy = dx / dlen, dy / dlen else dx, dy = lx, ly end

  local vz = math.max(v.z, cfg.BoostLift or 0.0)
  local hmax = math.sqrt(math.max(0.0, cfg.maxSpeed * cfg.maxSpeed - vz * vz))
  local h = math.max(hs, math.min(hs + (cfg.BoostSpeed or 0.0), hmax))
  s.vel = { x = dx * h, y = dy * h, z = vz }
  clampSpeed(s.vel, cfg.maxSpeed)
  s.estVel = { x = s.vel.x, y = s.vel.y, z = s.vel.z }
  s.boostCount = s.boostCount + 1
  s.lastTapSpeedAfter = swingSpeed(s.vel)
  releaseSling(string.format("tap boosted (%.0f deg from bottom, %.1f -> %.1f m/s)",
    angle, before, s.lastTapSpeedAfter), true)
  return true
end

-- One web-sling tick: runs the swing physics while SLINGING and the momentum carry / velocity
-- estimate otherwise. Shooting and letting go are jump taps, handled in init.lua's jump dispatch (C2WS-T30).
-- onUpdate only.
local function updateSling(dt)
  local s = WebSlinger.swing
  local player = Game.GetPlayer()
  if player == nil then
    if WebSlinger.state == States.SLINGING then releaseSling("no player", false) end
    s.carry, s.lastPos = false, nil
    return
  end

  local state = WebSlinger.state
  if state == States.SLINGING then
    if s.anchor == nil then
      -- Entered SLINGING without a rope: nothing to swing on.
      releaseSling("no anchor", false)
    elseif not WebSlinger.CheckWallCollisionDuringSwing() then
      -- Impact check runs before the physics step, which would otherwise slide V along the wall.
      WebSlinger.UpdateGrapplePhysics(dt)
    end
    return
  end

  if state == States.NONE then
    if s.carry then
      carryTick(player, dt)
    else
      trackVelocity(player, dt)
    end
    return
  end

  -- CLIMBING / WALLRUNNING own V's movement; web-sling stays out of the way.
  s.carry = false
  trackVelocity(player, dt)
end

local function onEnterSlinging()
  WebSlinger.IsGrappling = WebSlinger.swing.anchor ~= nil
  -- A re-sling ends any wall-jump flight now (C2WS-T12). Otherwise a swing that attaches and
  -- releases with carry inside one tick left wj.flying set, and the post-swing carry was treated
  -- as the old wall-jump's flight (wall catch and chain check against the stale launch wall).
  WebSlinger.wj.flying = false
end

local function onExitSlinging()
  local s = WebSlinger.swing
  local carry = s.releaseCarry
  if carry == nil then
    -- Left SLINGING through a direct SetState call, not releaseSling.
    carry = true
    s.lastRelease = "left SLINGING via SetState"
  end
  WebSlinger.IsGrappling = false
  s.propelling = false
  s.carry = carry and s.anchor ~= nil and s.pos ~= nil and s.vel ~= nil
  s.carryTime = 0.0
  s.releaseCarry = nil
  s.anchor, s.anchorNormal = nil, nil
end

-- No dedicated swing bind (C2WS-T30): shooting and letting go of the web both use the game's own
-- Jump action, read by modules/Input.lua, so there is nothing to bind under CET's Bindings tab.

--- The swing's section of the settings window: its readouts and tunables.
function Sling.DrawOverlay()
  local s, cfg = WebSlinger.swing, WebSlinger.sling
  ImGui.Text("Web-sling: tap jump mid-air to shoot at the crosshair, tap again to let go")
  ImGui.Text(string.format("Grappling: %s   Propel: %s   Carry: %s   Attaches: %d   Tap releases: %d",
    tostring(WebSlinger.IsGrappling), s.propelling and "ON" or "off", tostring(s.carry),
    s.attachCount, s.tapReleaseCount))
  if WebSlinger.IsGrappling and s.vel ~= nil then
    ImGui.Text(string.format("Rope: %.1f m   Speed: %.1f m/s   Time: %.2f s",
      s.ropeLength, swingSpeed(s.vel), s.time))
    if s.skimLowZ ~= nil then
      if s.skimGroundZ ~= nil then
        ImGui.Text(string.format("Arc low point: z %.1f   Ground: z %.1f   Clearance: %.1f m",
          s.skimLowZ, s.skimGroundZ, s.skimLowZ - s.skimGroundZ))
      else
        ImGui.Text(string.format("Arc low point: z %.1f   Ground: none in reach", s.skimLowZ))
      end
    end
  end
  ImGui.Text(string.format("Skims (rope shortened): %d   Ground slides: %d", s.skimCount, s.groundSlideCount))
  if s.lastTapAngle ~= nil then
    ImGui.Text(string.format("Boosts: %d   Last tap: %.0f deg from bottom, %.1f -> %.1f m/s (%+.1f)",
      s.boostCount, s.lastTapAngle, s.lastTapSpeedBefore, s.lastTapSpeedAfter,
      s.lastTapSpeedAfter - s.lastTapSpeedBefore))
  else
    ImGui.Text(string.format("Boosts: %d   Last tap: (none yet)", s.boostCount))
  end
  ImGui.Text("Last shot: " .. tostring(s.lastSearch))
  ImGui.Text("Last release: " .. tostring(s.lastRelease or "(none yet)"))
  cfg.AttachPropelSpeed = ImGui.SliderFloat("Attach propel speed", cfg.AttachPropelSpeed, 0.0, 35.0)
  cfg.PropelDuration = ImGui.SliderFloat("Propel duration", cfg.PropelDuration, 0.0, 1.0)
  cfg.PropelMinRopeFraction = ImGui.SliderFloat("Propel min rope fraction", cfg.PropelMinRopeFraction, 0.3, 1.0)
  cfg.BottomPumpAccel = ImGui.SliderFloat("Bottom pump accel", cfg.BottomPumpAccel, 0.0, 10.0)
  cfg.BottomPumpWindowDeg = ImGui.SliderFloat("Bottom pump window (deg)", cfg.BottomPumpWindowDeg, 0.0, 60.0)
  cfg.GroundClearance = ImGui.SliderFloat("Ground clearance", cfg.GroundClearance, 0.0, 5.0)
  cfg.SkimShortenRate = ImGui.SliderFloat("Skim shorten rate", cfg.SkimShortenRate, 1.0, 40.0)
  cfg.SkimMinSpeed = ImGui.SliderFloat("Skim min speed", cfg.SkimMinSpeed, 0.0, 20.0)
  cfg.BoostWindowDeg = ImGui.SliderFloat("Boost window (deg)", cfg.BoostWindowDeg, 0.0, 90.0)
  cfg.BoostSpeed = ImGui.SliderFloat("Boost speed", cfg.BoostSpeed, 0.0, 20.0)
  cfg.BoostLift = ImGui.SliderFloat("Boost lift", cfg.BoostLift, 0.0, 15.0)
  cfg.BoostSteerBlend = ImGui.SliderFloat("Boost steer blend", cfg.BoostSteerBlend, 0.0, 1.0)
  cfg.damping = ImGui.SliderFloat("Damping (per s)", cfg.damping, 0.0, 0.5)
  cfg.dampingFloorSpeed = ImGui.SliderFloat("Damping floor speed", cfg.dampingFloorSpeed, 0.0, 60.0)
  cfg.gravity = ImGui.SliderFloat("Swing gravity", cfg.gravity, 5.0, 30.0)
  cfg.steerAccel = ImGui.SliderFloat("Steer accel", cfg.steerAccel, 0.0, 20.0)
end

Sling.AimHeading = aimHeading
Sling.Release = releaseSling
Sling.Update = updateSling

--- Puts the swing's flag, tunables, live state and functions on the mod object and sets SLINGING's hooks.
function Sling.Install(mod)
  WebSlinger = mod
  for key, value in pairs(fields) do mod[key] = value end
  mod.AimHeading = aimHeading
  mod.UpdateGrapplePhysics = Sling.UpdateGrapplePhysics
  mod.StopGrapple = Sling.StopGrapple
  mod.TryJumpSling = Sling.TryJumpSling
  mod.TapReleaseSling = Sling.TapReleaseSling
  mod.StateHooks[States.SLINGING].onEnter = onEnterSlinging
  mod.StateHooks[States.SLINGING].onExit = onExitSlinging
end

return Sling

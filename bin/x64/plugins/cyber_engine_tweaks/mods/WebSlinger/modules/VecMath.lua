-- VecMath: the small vector helpers every WebSlinger module shares (moved out of init.lua by
-- C2WS-T84). Pure functions, no game state.

local VecMath = {}

local function vec4(x, y, z)
  return Vector4.new(x, y, z, 1.0)
end

local function lengthOf(v)
  return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

local function normalized(v)
  local len = lengthOf(v)
  if len < 1e-6 then return nil end
  return Vector4.new(v.x / len, v.y / len, v.z / len, 0.0)
end

local function smooth(previous, sample)
  return previous + (sample - previous) * 0.1
end

-- Flattens v to z = 0 and normalizes it; nil if it has (almost) no horizontal extent.
local function flatUnit(v)
  local len = math.sqrt(v.x * v.x + v.y * v.y)
  if len < 1e-4 then return nil end
  return Vector4.new(v.x / len, v.y / len, 0.0, 0.0)
end

VecMath.vec4 = vec4
VecMath.lengthOf = lengthOf
VecMath.normalized = normalized
VecMath.smooth = smooth
VecMath.flatUnit = flatUnit

return VecMath

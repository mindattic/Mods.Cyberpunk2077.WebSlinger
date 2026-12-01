-- WorldDraw: draws world-space points and lines on the screen's background layer (moved out of
-- init.lua by C2WS-T84). The wall probe's debug lines (C2WS-T4) and the cable's anchor dot
-- (C2WS-T25) share it. Stateless.

local PlayerGlue = require("modules/PlayerGlue")

local WorldDraw = {}

-- Projects a world point to screen pixels. Returns nil when the point is behind the camera or
-- far off-screen.
local function worldToScreen(point)
  return PlayerGlue.WorldToScreen(point, 1.5, true)
end

local function drawWorldLine(drawList, a, b, color, thickness)
  local ax, ay = worldToScreen(a)
  local bx, by = worldToScreen(b)
  if ax == nil or bx == nil then return end
  ImGui.ImDrawListAddLine(drawList, ax, ay, bx, by, color, thickness)
end

local function drawWorldPoint(drawList, p, color, radius)
  local x, y = worldToScreen(p)
  if x == nil then return end
  ImGui.ImDrawListAddCircleFilled(drawList, x, y, radius, color)
end

WorldDraw.Line = drawWorldLine
WorldDraw.Point = drawWorldPoint

return WorldDraw

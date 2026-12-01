-- Input: the one place WebSlinger reads the game's own input actions (C2WS-T83).
--
-- Every move uses whatever the player has bound to move and jump (keyboard or gamepad), read from
-- PlayerPuppet:OnAction, so there is nothing to bind under CET's Bindings tab. Before C2WS-T83 two
-- OnAction listeners (the climb's and the wall-run's) both parsed Jump, so one press was read twice
-- and their order decided which move saw it. Now one listener reads it once and hands the press to
-- Input.onJumpPressed, which the composition root sets to route it by state; the movement axes are
-- kept here for every move that reads them.

local Input = {
  moveX = 0.0,  -- latest MoveX axis (strafe, -1..1)
  moveY = 0.0,  -- latest MoveY axis (forward/back on the ground, up/down on a wall, -1..1)
  -- Called once per Jump BUTTON_PRESSED; set by init.lua. Only queues: onUpdate does the work.
  onJumpPressed = nil,
}

local function isPress(action)
  local ok, kind = pcall(function() return ListenerAction.GetType(action).value end)
  return ok and kind == "BUTTON_PRESSED"
end

--- Registers the one OnAction listener. Call once, from onInit.
function Input.Install()
  Observe("PlayerPuppet", "OnAction", function(_, action)
    -- This action fires on every bound input, not just Jump: read its name once.
    local ok, name = pcall(function() return Game.NameToString(ListenerAction.GetName(action)) end)
    if not ok then return end
    if name == "MoveX" then
      Input.moveX = ListenerAction.GetValue(action)
    elseif name == "MoveY" then
      Input.moveY = ListenerAction.GetValue(action)
    elseif name == "Jump" and isPress(action) and Input.onJumpPressed ~= nil then
      Input.onJumpPressed()
    end
  end)
end

return Input

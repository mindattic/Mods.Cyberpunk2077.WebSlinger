-- StateMachine: the traversal state machine (C2WS-T5) with the re-sling loop's transition log
-- (C2WS-T12), moved out of init.lua by C2WS-T84. Install(mod) puts the state, the per-state hook
-- table and SetState on the mod object; every mechanic reads and changes the state only through
-- them, and sets its own state's hooks in its own Install.

local StateMachine = {}
local WebSlinger = nil -- the mod object (init.lua), handed over by StateMachine.Install

-- Traversal states (C2WS-T5). Every mechanic reads and changes the current state only through
-- WebSlinger.state and WebSlinger.SetState; never assign WebSlinger.state directly.
local States = {
  NONE = "NONE",
  CLIMBING = "CLIMBING",
  WALLRUNNING = "WALLRUNNING",
  SLINGING = "SLINGING",
}

-- Every state, for building the per-state hook table below.
local STATE_ORDER = { States.NONE, States.CLIMBING, States.WALLRUNNING, States.SLINGING }

-- How many recent transitions the debug panel's transition log keeps (C2WS-T12).
local TRANSITION_LOG_SIZE = 16

-- Per-state hook pair. onExit(oldState) runs on the state being left, then onEnter(newState) on
-- the state being entered. Each mechanic's module sets its own state's pair; NONE keeps the no-ops.
local function noop() end
local StateHooks = {}
for _, name in ipairs(STATE_ORDER) do
  StateHooks[name] = { onEnter = noop, onExit = noop }
end

--- Moves the traversal state machine to newState.
-- Logs the transition and runs the old state's onExit then the new state's onEnter, each exactly
-- once. Setting the current state again is a no-op (no log, no hooks). Unknown states are
-- rejected with a log line. Returns true if a transition happened.
function StateMachine.SetState(newState)
  if StateHooks[newState] == nil then
    print("[WebSlinger] SetState: unknown state '" .. tostring(newState) .. "' ignored")
    return false
  end

  local oldState = WebSlinger.state
  if newState == oldState then return false end

  -- Commit the new state before running hooks so a hook that reads WebSlinger.state (or calls
  -- SetState itself) sees the post-transition value.
  WebSlinger.state = newState
  WebSlinger.transitionCount = WebSlinger.transitionCount + 1
  WebSlinger.lastTransition = {
    from = oldState,
    to = newState,
    clock = os.clock(),
    wallTime = os.date("%H:%M:%S"),
  }
  print(string.format("[WebSlinger] state %s -> %s (#%d)", oldState, newState, WebSlinger.transitionCount))

  -- Re-sling loop log (C2WS-T12): every swing starts from NONE, so the log shows a NONE between
  -- every two SLINGING entries.
  local log = WebSlinger.transitionLog
  log[#log + 1] = string.format("#%d %s %s -> %s", WebSlinger.transitionCount,
    WebSlinger.lastTransition.wallTime, oldState, newState)
  if #log > TRANSITION_LOG_SIZE then table.remove(log, 1) end

  local exitHook = StateHooks[oldState] and StateHooks[oldState].onExit
  if exitHook then exitHook(oldState) end
  local enterHook = StateHooks[newState].onEnter
  if enterHook then enterHook(newState) end
  return true
end

StateMachine.States = States
StateMachine.StateHooks = StateHooks

--- Puts the traversal state on the mod object: States, state (NONE), the last transition, the
-- transition log, the per-state hook table and SetState.
function StateMachine.Install(mod)
  WebSlinger = mod
  mod.States = States
  mod.state = States.NONE
  mod.lastTransition = nil -- { from, to, clock, wallTime } of the most recent SetState, nil if none yet
  mod.transitionCount = 0
  mod.transitionLog = {}    -- last TRANSITION_LOG_SIZE transitions, oldest first, for the debug panel (C2WS-T12)
  mod.StateHooks = StateHooks
  mod.SetState = StateMachine.SetState
end

--- The state's section of the settings window: current state, last transition, transition log.
function StateMachine.DrawOverlay()
  ImGui.Text("State: " .. WebSlinger.state)
  local last = WebSlinger.lastTransition
  if last then
    ImGui.Text(string.format("Last transition: %s -> %s at %s (%.1fs ago, #%d)",
      last.from, last.to, last.wallTime, os.clock() - last.clock, WebSlinger.transitionCount))
  else
    ImGui.Text("Last transition: (none yet)")
  end

  -- Re-sling loop verification (C2WS-T12): the recent transitions, newest last. A clean
  -- swing -> run -> jump -> swing take shows a NONE between every two SLINGING entries.
  if ImGui.CollapsingHeader("Transition log") then
    for _, line in ipairs(WebSlinger.transitionLog) do
      ImGui.Text(line)
    end
    if ImGui.Button("Clear transition log") then
      WebSlinger.transitionLog = {}
    end
  end
end

return StateMachine

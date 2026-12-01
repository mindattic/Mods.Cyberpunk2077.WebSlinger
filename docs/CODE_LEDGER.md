# Code ledger: Mods.Cyberpunk2077.WebSlinger

Every tracked source file and the ticket in this repo's tree that accounts for it (MAT-T484; method:
`mindattic-agent-standard/docs/build-up.md`). Regenerate with
`tickets ledger Mods.Cyberpunk2077.WebSlinger`. Rows marked `assigned`
are written by agents and kept on regeneration; a folder row (ending in `/`) covers every file under it.

**Accounted: 17 of 17 files (100%, by reading).** Unseated: 0. Unaccounted: 0. The tool
(`tickets ledger --out`, 2026-12-01, after the C2WS-T84 split) still reports 1 of 1: its source pattern skips
`bin/` (M.TIX-T671), so the 16 mod files are seated only by the assigned rows below, which it keeps but does
not count. Each moved file sits with the feature or story that owns its behaviour (R68); a file serving two
epics stays with the debt story that created it (R7).

## Assigned

| Path | Ticket | How | Note |
|---|---|---|---|
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/init.lua` | C2WS-T80 | assigned | Composition root after the C2WS-T84 split (192 lines): mod object with the version line, module Installs, Jump routing and dispatch, CET handlers and frame order; the built membrane joining E1 to E3 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/StateMachine.lua` | C2WS-T67 | assigned | States, hooks, SetState (C2WS-T5) and the transition log (C2WS-T12): two stories of F2.1 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Raycast.lua` | C2WS-T4 | assigned | ExecuteSmartRaycast, IsGrounded, the forward wall probe, its debug overlay and the frame-time counters |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallImpact.lua` | C2WS-T7 | assigned | Swing impact: latch or run |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Climb.lua` | C2WS-T8 | assigned | Wall-latch (TriggerWallLatch), climb, mantle, god-mode toggle with its shutdown and retry (from the C2WS-T45 sweep, 0d46c3a) |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallRun.lua` | C2WS-T67 | assigned | Wall-run (C2WS-T9), drop-off (C2WS-T10) and the manual head-on latch probe sharing its tunables (C2WS-T21): three stories of F2.1 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallJump.lua` | C2WS-T11 | assigned | Wall-jump, in-flight wall catch, chain |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Sling.lua` | C2WS-T64 | assigned | Pendulum, momentum carry and velocity estimate (C2WS-T6), tap shoot/release (T30), keeps speed (T32), ground skim (T33), timed boost (T35): F1.1 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Anchor.lua` | C2WS-T64 | assigned | Direct aim (C2WS-T30) and auto-anchor assist (C2WS-T34): F1.1 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Rope.lua` | C2WS-T65 | assigned | Drawn cable (C2WS-T25), hand slot (T26), start below the frame (T29): F1.2 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/CameraFx.lua` | C2WS-T65 | assigned | Eased tilt, impact shake and FOV punch (C2WS-T13), speed FOV (T36): F1.2 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/PeterText.lua` | C2WS-T17 | assigned | Peter Parker intro text overlay |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Input.lua` | C2WS-T83 | assigned | The one OnAction listener (move axes, Jump); serves every move of E1 and E2, so it stays with the debt that created it (R7, R68) |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/PlayerGlue.lua` | C2WS-T82 | assigned | Every game read and write of V and her camera; serves E1 and E2, so it stays with the debt that created it (R7, R68); ShootDodge holds its own copy (R35, no owner repo) |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/VecMath.lua` | C2WS-T84 | assigned | Pure vector helpers shared by both epics' modules; created by the split |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WorldDraw.lua` | C2WS-T84 | assigned | World-to-screen line and point drawing shared by the probe overlay (E2) and the cable (E1); created by the split |
| `tools/package.ps1` | C2WS-T16 | assigned | Builds the Vortex zip named from init.lua's version; a drifted fork of ShootDodge's (R14, no owner repo, R35) |

## Every file

| Path | Status | Ticket | From | Other tickets in its history |
|---|---|---|---|---|
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/init.lua` | accounted | C2WS-T80 | assigned |  |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Anchor.lua` | accounted | C2WS-T64 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/CameraFx.lua` | accounted | C2WS-T65 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Climb.lua` | accounted | C2WS-T8 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Input.lua` | accounted | C2WS-T83 | assigned |  |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/PeterText.lua` | accounted | C2WS-T17 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/PlayerGlue.lua` | accounted | C2WS-T82 | assigned |  |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Raycast.lua` | accounted | C2WS-T4 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Rope.lua` | accounted | C2WS-T65 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/Sling.lua` | accounted | C2WS-T64 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/StateMachine.lua` | accounted | C2WS-T67 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/VecMath.lua` | accounted | C2WS-T84 | assigned |  |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallImpact.lua` | accounted | C2WS-T7 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallJump.lua` | accounted | C2WS-T11 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WallRun.lua` | accounted | C2WS-T67 | assigned | C2WS-T84 |
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/modules/WorldDraw.lua` | accounted | C2WS-T84 | assigned |  |
| `tools/package.ps1` | accounted | C2WS-T16 | assigned |  |

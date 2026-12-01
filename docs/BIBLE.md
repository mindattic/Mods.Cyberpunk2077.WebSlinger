---
layer: bible
status: living
---
# Cyberpunk2077.WebSlinger — Project Bible

> Single source of truth for what WebSlinger IS, is NOT, and the rules that keep it coherent.
> README says how to install and build it; this says how to think about it. The finish line lives in
> `docs/RELEASE.md`.

## 1. The one sentence {#C2WS-§1}
WebSlinger gives V Spider-Man 2 style traversal in Night City: web-swinging, wall-run, wall-jump and a
Mantis Blades wall-climb, all on the game's own Jump.

## 2. The product promise {#C2WS-§2}
- Nothing to bind: mid-air, tap jump to shoot a web at the crosshair, tap again to let go with your momentum.
- Swings keep speed like a pendulum, skim the street, and reward a well-timed release.
- Needs only Cyber Engine Tweaks; uninstalling leaves nothing behind (no save-game state).

## 3. What it is NOT {#C2WS-§3}
- Not a replacement for the game's own grapple: it runs as a parallel state.
- Not a model or animation mod: no Monowire mesh, no archive files (the swing line is drawn).
- Not redscript, TweakXL, ArchiveXL, Codeware or RED4ext.

## 4. Architecture canon {#C2WS-§4}
```
CET overlay (Enabled tick, sliders, debug) 
        |
init.lua (composition root): Input (one PlayerPuppet OnAction listener) -> traversal state machine
          NONE / SLINGING / WALLRUN / CLIMBING ...  -> raycasts (wall detection, anchor search)
          -> velocity / teleport writes, camera FOV and tilt, drawn swing line
tools/package.ps1 -> dist/WebSlinger-<version>.zip (game-rooted, git-tracked .lua only)
```
### 4.1 Modules
`bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/init.lua` is the composition root (installs the modules,
routes Jump, runs the CET handlers in one frame order); `modules/` holds one file per behaviour, each drawing its
own overlay section (C2WS-T84): StateMachine, Raycast, Sling, Anchor, Rope, WallImpact, Climb, WallRun, WallJump,
CameraFx, PeterText; shared: Input (C2WS-T83), PlayerGlue (C2WS-T82), VecMath, WorldDraw.
### 4.2 Domain model
Anchor, web (fixed-length rope), swing arc, wall normal, traversal state, tunables (`cfg`).
### 4.3 Key services
Find anchor (direct aim, auto-anchor fallback), attach (propel then elastic), swing, release, latch, climb, run.

## 5. The Laws {#C2WS-§5}
Inherits `MindAttic.HouseRules.md` by reference.
1. {#C2WS-LAW-1} CET Lua only; a native plugin only if CET provably cannot do it (it has not been needed).
2. {#C2WS-LAW-2} Everything uses the game's Jump; no new bindings.
3. {#C2WS-LAW-3} Undo every side effect (god mode, FOV, tilt) on state exit and on mod shutdown.
4. {#C2WS-LAW-4} Every tunable is a `cfg` value with an overlay slider.
5. {#C2WS-LAW-5} The release zip holds only git-tracked `.lua` under the mod folder, rooted at the game folder.

## 6. Verified state {#C2WS-§6}
- 1.0.0 in the repo (`dist/WebSlinger-1.0.0.zip`, C2WS-T43), played in game: tap-jump web, pendulum swing,
  ground skim, auto-anchor, timed boost, speed FOV (C2WS-T30 to T36); bughunt fixes C2WS-T45 to T47.
- Head-on wall latch (C2WS-T21) reported not working; instrumented in 8c7fc71, waiting on a live log (C2WS-T27).

## 7. Active frontier {#C2WS-§7}
See `docs/RELEASE.md`: the head-on latch fix, then the Nexus page and upload.

## 8. Quality bar {#C2WS-§8}
A change is done when `luac -p` passes, the zip packages, the move works in game with the overlay off, and
`docs/DESIGN.md` records the rule and its verification status.

## 9. Glossary {#C2WS-§9}
- **CET**: Cyber Engine Tweaks, the Lua runtime and overlay.
- **SM2**: Marvel's Spider-Man 2, the feel reference.
- **Latch**: entering CLIMBING on a wall.

---
layer: spec
status: living
---
# Mods.Cyberpunk2077.WebSlinger — Product specification

> The complete product, written down before it is built (owner, 2026-11-30, MAT-T360). Every epic, feature and
> story the finished mod will have is listed here, built or not. The ticket tree mirrors this file one to one:
> every ID below is a ticket. Nothing gets built unless it is here, and anything taken out of here is closed wont-do
> in the tree. `docs/RELEASE.md` says which part of this the current milestone delivers.

## 1. Product definition
In `docs/ECOSYSTEM.md` (the workspace's source), this repo is a product in the Mods family, a standalone Cyberpunk 2077 mod; no Cyberpunk shared kit exists.

WebSlinger is a Cyber Engine Tweaks (Lua) mod for Cyberpunk 2077 that gives V Marvel's Spider-Man 2 traversal in
Night City: web-swinging, wall-run, wall-jump and a Mantis Blades wall-climb, all on the game's own Jump, with
nothing to bind. It is for PC players who want to cross the city by swinging instead of driving. The finished mod
is published on Nexus Mods, needs only CET, and covers Spider-Man 2's full traversal kit: swing, wall moves, web
zip, dive, web wings and corner whip.

## 2. Scope boundary
### 2.1 In the product
- Web-swing: direct-aim web on Jump, pendulum swing that keeps speed, ground skim, auto-anchor, timed boost, release.
- Wall traversal: wall detection, wall-run, wall-jump, wall-latch and climb, re-sling loop with no ground touch.
- Swing look and feel: drawn cable from V's hand, speed FOV, camera tilt and impact feedback.
- Advanced moves: web zip, dive into swing, web wings, corner whip.
- Install and onboarding: a Vortex-ready zip needing only CET, a Peter Parker intro text, a Nexus page.

### 2.2 Never in the product
- A RED4ext native plugin, redscript, TweakXL, ArchiveXL or Codeware: CET Lua has done everything so far (C2WS-LAW-1).
- A Monowire mesh, new animations or archive files: there is no model path from CET, so the line is drawn (C2WS-T26).
- New key bindings: every move uses the game's Jump (C2WS-LAW-2).
- Replacing the game's own grapple: WebSlinger runs as a parallel state.
- Save-game state: uninstalling leaves nothing behind.
- Open-ended "exhaustive bughunt" passes (C2WS-T51): bugs are filed and fixed one by one.

## 3. Users and roles
- **Player** (PC, Cyberpunk 2077 with CET): swings, runs and climbs through Night City and tunes moves in the overlay.
- **Owner**: plays each build in game, signs off releases, creates the Nexus page by hand.
- **Nexus visitor**: reads the page, installs with Vortex or by hand.

## 4. Requirements
Status is **built** (closed ticket, with evidence) or **MS-n**: the milestone in §7 that delivers it.

### E1. Web-swinging — C2WS-T63 — built
Spider-Man 2 style web-swing on the game's Jump.

#### F1.1 Shoot, swing, release — C2WS-T64 — built
- **S1.1.1 Web-sling base** — C2WS-T6 — built. As V, I want to fire a cable at a nearby structure and swing on it,
  so that I can start web-slinging instead of walking. Evidence: 8586367.
- **S1.1.2 Tap to shoot, tap to let go** — C2WS-T30 — built. Given V is mid-air, when jump is tapped, then a web
  attaches at the crosshair (propel, then elastic swing); another tap lets go. Evidence: 76d79f4.
- **S1.1.3 Mid-air web toward the look direction** — C2WS-T22 — built (folded into C2WS-T30).
- **S1.1.4 Pendulum that keeps speed** — C2WS-T32 — built. Given a swing, when V passes the bottom of the arc, then
  her speed is kept, not reeled in. Evidence: 390495b.
- **S1.1.5 Ground skim** — C2WS-T33 — built. Given a low arc, when V nears the street, then the web shortens so she
  skims instead of landing. Evidence: a0bea9f.
- **S1.1.6 Auto-anchor fallback** — C2WS-T34 — built. Given the crosshair misses, when geometry exists above and
  ahead, then the web attaches there; open sky still misses. Evidence: 2e8d6c1.
- **S1.1.7 Timed swing boost** — C2WS-T35 — built. Given a tap near the arc bottom, then V exits forward faster;
  elsewhere a plain release. Evidence: 94b6dd8.

#### F1.2 Swing look and feel — C2WS-T65 — built
- **S1.2.1 Visible cable** — C2WS-T25 — built. A thick glowing cable is drawn hand to anchor. Evidence: 328faf7.
- **S1.2.2 Hand-anchored line** — C2WS-T26 — built. The line starts at V's right hand. Evidence: 9dd04f7.
- **S1.2.3 Cable start below the frame** — C2WS-T29 — built. Evidence: 80bd06f.
- **S1.2.4 Speed-scaled FOV** — C2WS-T36 — built. FOV eases wider with speed and always restores. Evidence: bbe4edb.
- **S1.2.5 Camera tilt and impact feedback** — C2WS-T13 — built.

### E2. Wall traversal — C2WS-T66 — built
Wall-run, wall-jump and climb, chained into the swing.

#### F2.1 Run, jump and climb walls — C2WS-T67 — built
- **S2.1.1 Wall detection** — C2WS-T4 — built. Raycasts find walls and their normals, with a debug overlay.
- **S2.1.2 Traversal state machine** — C2WS-T5 — built. NONE / SLINGING / WALLRUN / CLIMBING.
- **S2.1.3 Swing impact: latch or run** — C2WS-T7 — built. A head-on impact latches; a glancing one wall-runs.
- **S2.1.4 Wall-latch and climb** — C2WS-T8 — built. V climbs in the wall plane and climb-jumps off.
- **S2.1.5 Wall-run** — C2WS-T9 — built. Sticky run along the wall with camera tilt.
- **S2.1.6 Wall-run drop-off** — C2WS-T10 — built.
- **S2.1.7 Wall-jump** — C2WS-T11 — built. Chainable between facing walls.
- **S2.1.8 Re-sling loop** — C2WS-T12 — built. Swing, run, jump, swing with no ground touch.

### E3. Install and first run — C2WS-T68 — built
#### F3.1 Package and intro — C2WS-T69 — built
- **S3.1.1 Vortex-ready zip** — C2WS-T16 — built. `tools/package.ps1` builds a game-rooted zip of tracked `.lua`.
- **S3.1.2 Peter Parker intro** — C2WS-T17 — built. An overlay intro in Spider-Man's voice explains the moves.
- **S3.1.3 Release 1.0.0** — C2WS-T43 — built. Evidence: `dist/WebSlinger-1.0.0.zip`, c0f74e7.
- **S3.1.4 Master switch lets go** — C2WS-T78 — built. Enabled starts off each session; off releases every state.
  Evidence: 962a873, 3237266.
- **S3.1.5 Settings only with the CET overlay** — C2WS-T79 — built (C2WS-T46, T47 below it). Evidence: 33cdea8,
  3ffeb58.

**Built membrane** — C2WS-T80: `init.lua`'s event handlers and frame order join E1 to E3 (R17); shutdown restores god
mode, FOV and tilt (0d46c3a). C2WS-T21 (the head-on latch, 6d47017) is seated under F2.1.

**Debt from the comb (MAT-T484)**, all built: the whole mod was one 2,797-line `init.lua`. C2WS-T81 removed
switched-off paths, debug buttons and stale comments (efc282e); C2WS-T82 put the game reads (camera forward written
three times) in `modules/PlayerGlue.lua` (bdd0971); C2WS-T83 reads Jump once in `modules/Input.lua` (aedfd54);
C2WS-T84 split the file into one module per behaviour, each drawing its own settings section, leaving `init.lua` as the
192-line composition root (17cd1f0, 6b87b10, 843a9d6, 2d94ba6). Lua parse plus the zip build stand in for a build
(R15); no recorded in-game run exists after the split, so the in-game check is the owner's (R81).

### E4. Wall traversal works as described — C2WS-T52 — MS-83
#### F4.1 Head-on wall latch — C2WS-T53 — MS-83
- **T4.1.1 Head-on latch reported not working** — C2WS-T27 — MS-83. Given V jumps head-on into a wall, when she
  touches it, then she latches and enters CLIMBING (instrumented in 8c7fc71; needs a live repro log).

### E5. Nexus release — C2WS-T54 — MS-83
#### F5.1 Nexus page — C2WS-T55 — MS-83
- **T5.1.1 Page text and overview status** — C2WS-T57 — MS-83. `docs/NEXUS_PAGE.md` written; `docs/overview.md`
  Status describes 1.0.0.
- **T5.1.2 Page images** — C2WS-T58 — MS-83. Logo, header and the in-game screenshot list.
#### F5.2 Nexus publish — C2WS-T56 — MS-83
- **T5.2.1 nexus.json, workflow, upload** — C2WS-T59 — MS-83. After the owner creates the page: publish pipeline as
  in Mods.RogueTrader.Overwatch, the file live.

### E6. Spider-Man 2 move set — C2WS-T77 — MS-155
#### F6.1 Advanced swing moves — C2WS-T70 — MS-155
- **S6.1.1 Web zip** — C2WS-T71 — MS-155. As a player, I want a quick double tap mid-air to zip V forward, so that
  I can turn sharply between swings. Given V is mid-air with no web, when jump is double-tapped in the window, then
  V dashes along her look heading and can shoot the next web at once. Supersedes C2WS-T37.
- **S6.1.2 Dive into swing** — C2WS-T72 — MS-155. As a player, I want to dive to gain speed and turn it into a
  faster swing. Given V falls with the camera pitched down past the dive angle, when she shoots a web, then the
  swing keeps her dive speed. Supersedes C2WS-T38.
- **S6.1.3 Web wings** — C2WS-T73 — MS-155. As a player, I want to glide while slowly losing height. Given V is
  mid-air with web wings on and no web, then she glides at a capped sink rate; a web shot ends the glide.
  Supersedes C2WS-T39.
- **S6.1.4 Corner whip** — C2WS-T74 — MS-155. As a player, I want the web to wrap a corner. Given the anchor sits
  on a corner edge, when V swings past it, then the rope wraps and V exits along the cross street without losing
  speed. Supersedes C2WS-T40.
#### F6.2 2.0 polish and release — C2WS-T75 — MS-155
- **S6.2.1 2.0.0 on Nexus** — C2WS-T76 — MS-155. Given the four moves work in game, when 2.0.0 is packaged and
  uploaded, then the page, changelog and `docs/overview.md` describe every move and the owner signs off in game.

**Membranes**: C2WS-T86 (F5.1, page text and images ready to create), C2WS-T85 (E5, page and upload agree live),
C2WS-T87 (F6.1, the four moves share Jump, the carry and the window), C2WS-T88 (E6, the moves, docs and package in one
zip); the 2.0.0 sign-off C2WS-T76 requires C2WS-T88 (R51).

## 5. Non-functional requirements
- PC Cyberpunk 2077 2.x with Cyber Engine Tweaks; nothing else required.
- Every side effect (god mode, FOV, tilt) is undone on state exit and on mod shutdown (C2WS-LAW-3).
- Every tunable is a `cfg` value with an overlay slider (C2WS-LAW-4); the mod starts disabled each session.
- The zip holds only git-tracked `.lua` under the mod folder, rooted at the game folder (C2WS-LAW-5).

## 6. Interfaces and dependencies
- **Platform (per `docs/ECOSYSTEM.md`):** shipping: the Nexus auto-publish workflow (C2WS-T59); the plan: MindAttic.Tickets.
- Cyber Engine Tweaks: input observers, raycasts, velocity and camera writes, ImGui overlay.
- Mods.Cyberpunk2077.ShootDodge: the model for `docs/NEXUS_PAGE.md`; Mods.RogueTrader.Overwatch: the model for
  `nexus.json` and the publish workflow.
- Nexus Mods: the page (created by the owner) and the uploaded file.

## 7. Release sequence
1. **MS-83 — WebSlinger 1.x on Nexus, working** (active): E4 Traversal fixes, E5 Nexus release.
2. **MS-155 — WebSlinger 2.0: the full Spider-Man 2 move set**: E6, ending with F6.2 polish and release. Reaching it
   finishes the mod.

## 8. Change log
| Date | Change to scope | Ticket |
|---|---|---|
| 2026-11-30 | Specification written from README, BIBLE, DESIGN, code and the ticket history. The four Spider-Man 2 extras the reset closed as "future" (C2WS-T37..T40) are the finished mod's last milestone, MS-155, under the owner's "design the complete product" direction. | MAT-T400 |
| 2026-11-30 | MAT-T462 single-source pass: 2 renamed (C2WS-T27, C2WS-T52; the "Traversal fixes" epic reworded as the outcome "Wall traversal works as described"), 0 buckets dissolved, 1 requires added (MS-155 work after the MS-83 Nexus upload), 0 platform re-points | MAT-T474 |
| 2026-12-01 | Build-up plan phase: init.lua read (the ledger cannot see bin/); built C2WS-T78, T79, membrane T80, T21 seated; debt T81 to T84; membranes T85 to T88 | MAT-T484 |
| 2026-12-01 | Build-up build phase: debt C2WS-T81 to T84 built (no scope change: switched-off paths removed, init.lua split into 15 modules plus the composition root) | C2WS-T84 |

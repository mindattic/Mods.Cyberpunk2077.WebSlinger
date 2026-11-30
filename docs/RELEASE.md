---
layer: release
status: living
---
# Mods.Cyberpunk2077.WebSlinger — Release charter

> The one finish line this repo is working toward. Every open ticket in this repo sits under one of the epics
> below, and every epic is part of the milestone. Work that does not fit is out of scope until this milestone is
> reached (owner, 2026-11-27, MAT-T319).

## 1. What this is
A Cyber Engine Tweaks (Lua) mod for Cyberpunk 2077 that gives V Spider-Man 2 style traversal: web-swinging,
wall-run, wall-jump and Mantis Blades wall-climb.

## 2. The milestone: WebSlinger 1.x on Nexus, working {#milestone}
- **Milestone:** MS-83, "WebSlinger 1.x on Nexus, working"
- **Published means:** a `WebSlinger-<version>.zip` file on a Nexus Mods page for Cyberpunk 2077, installable
  with Vortex or by hand, needing only CET.
- **The natural stopping point:** the 1.0.0 swing, wall-run, wall-jump and climb are in; the one reported
  traversal bug (head-on wall latch) is fixed; and the mod has a Nexus page and an uploaded file. The remaining
  Spider-Man 2 moves (zip, dive, web wings, corner whip) were always marked "future" and wait.

## 3. Done when (acceptance checks)
1. build — `tools/package.ps1` builds `dist/WebSlinger-<version>.zip` clean on main.
2. exists — the WebSlinger file is live on its Nexus Mods page.
3. signoff — the owner swings, wall-runs, wall-jumps and latches head-on onto a wall in game on the published build.

## 4. Epics, in priority order
| Priority | Epic (ticket) | What it delivers | Features |
|---|---|---|---|
| 900 | C2WS-T52 Traversal fixes | The reported head-on wall-latch bug fixed | C2WS-T53 Head-on wall latch (990) |
| 800 | C2WS-T54 Nexus release | Page text, images and the uploaded file | C2WS-T55 Nexus page (890), C2WS-T56 Nexus publish (880) |

After this milestone: MS-155 "WebSlinger 2.0: the full Spider-Man 2 move set", epic C2WS-T77 (700). The whole
product, built and to build, is in `docs/SPEC.md`.

## 5. Out of scope (not before this milestone)
- Web zip, dive, web wings, corner whip — scheduled for MS-155 (C2WS-T71..T74), not this milestone.
- Permanent rejections (RED4ext plugin, Monowire mesh, new bindings, open-ended bughunts) are on the spec's
  "Never in the product" list.

## 6. Current verified state
- 1.0.0 released in the repo (`dist/WebSlinger-1.0.0.zip`, C2WS-T43) with the tap-jump web, pendulum swing,
  auto-anchor, timed boost, speed FOV (C2WS-T30 to T36) and bughunt fixes (C2WS-T45 to T47).
- The head-on latch is instrumented (8c7fc71) and waits on a live repro log (C2WS-T27 notes).
- No `nexus.json`, Nexus page text or page images exist yet.

## 7. Decision record
- 2026-11-27 — charter drafted from README/DESIGN/tickets; Legion vote: Approve, 7/7 answering, Plurality quorum, no dissent.
- Triage: 6 open → wont-do 5 (C2WS-T37..T40 SM2 future extras, C2WS-T51 bughunt), kept 1 (C2WS-T27); 3 new tasks (C2WS-T57 NEXUS_PAGE.md, C2WS-T58 page images, C2WS-T59 publish).
- 2026-11-30 — MAT-T360 consolidation: 9 open → done 0, superseded 0, wont-do 0, kept 9; spec: built 23, active 4, next milestones 5 stories (MS-155).

# Nexus Mods page: WebSlinger

Not published yet (the live link goes here once uploaded). Copy each field into the Nexus Mods upload form.
The description is BBCode, which is what Nexus's editor accepts in source mode.

## Before uploading

The committed `dist/WebSlinger-1.0.0.zip` (3ffeb58) was played in game and carries the bughunt fixes
(C2WS-T45 to T47). The code on main has changed since: the master switch lets go of every move (C2WS-T78), and a
refactor with no intended behaviour change removed switched-off paths and debug buttons and split `init.lua` into
`modules/` (C2WS-T81 to T84). Nobody has played that code yet. Before `tools/package.ps1` rebuilds the zip for
upload (C2WS-T59):

- [ ] Load a save with the rebuilt mod: the CET console shows `[WebSlinger] loaded` and no Lua error, also after
      CET's "Reload all mods" with the overlay open (the WebSlinger window still shows).
- [ ] Tick **Enabled** and, in one take: swing, glance off a wall into a wall-run, wall-jump, swing again, hit a
      wall head-on to latch and climb, climb-jump off, swing again. No error, no stuck state; the window's
      transition log shows a `NONE` between every two `SLINGING` entries.
- [ ] Jump facing a wall from the ground latches V onto it (C2WS-T21; reported not working, C2WS-T27). If it
      still fails, either fix it first or keep the Known limitations line below.
- [ ] Untick **Enabled** mid-swing and mid-climb: V lets go at once. Quit: FOV and camera roll are back to
      normal and V takes fall damage again.
- [ ] Decide the version: keep 1.0.0, or bump `version` in `init.lua` (for example to 1.0.1) since the zip's
      code changed, and add the changelog line below to match.
- [ ] Take the in-game screenshots listed under Images and put their links in the description.

## Mod name

WebSlinger (Spider-Man 2 traversal)

## Version

1.0.0 (the `version` in `init.lua`). Upload `dist/WebSlinger-<version>.zip`, built by `tools/package.ps1` (see
`docs/overview.md`, "Building and packaging"). It is rooted at the game folder and holds only
`bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/` (`init.lua` and `modules/`), nothing else.

On the Files tab: category **Main files**, name "WebSlinger", the version above, and leave Vortex installation on
(the default). Vortex's Cyberpunk 2077 extension installs this layout on its own.

## Changelog

- **1.0.0:** first release.
  - Web-swing on the game's own Jump: mid-air, tap jump to shoot a web at the crosshair; V is tugged in, then
    swings on a fixed-length rope that keeps her speed through the bottom of the arc. Tap again to let go.
  - A tap near the bottom of the arc lets go with a forward boost, Spider-Man 2's swing jump.
  - Ground skim: a low arc shortens the web so V skims the street instead of landing.
  - Auto-anchor: when the crosshair misses, the web finds a point above and ahead along V's travel. Open sky
    still misses.
  - Wall-run: jump with a wall at your side, or glance off one mid-swing at speed. Up to 3 seconds; hold back to
    brake.
  - Mantis Blades wall-climb: hit a wall head-on mid-swing to latch on, climb with the movement keys, mantle over
    the top, no fall damage while on the wall. No cyberware needed.
  - Wall-jump off a climb or a wall-run, chainable between facing walls.
  - Look and feel: a glowing cable from V's hand, speed FOV, eased wall-run camera tilt, impact shake and FOV
    punch.
  - A text from Peter Parker explaining the moves (sent from the overlay).
  - Every setting is a slider in the CET overlay; the mod starts off each session and the window shows only with
    the overlay open.
  - A Vortex-ready zip.

## Category

Gameplay

## Summary (max 350 characters)

Marvel's Spider-Man 2 traversal for V, on the game's own Jump: mid-air, tap jump to shoot a web at the crosshair and swing, tap again to let go. Pendulum swings that keep speed, ground skims, timed boosts, wall-runs, wall-jumps and a Mantis Blades wall-climb. Nothing to bind. Needs only Cyber Engine Tweaks.

## Tags

Gameplay, Movement, Traversal, Parkour, Spider-Man, Cyber Engine Tweaks, Immersion

## Requirements

Add this on the upload form's Requirements tab ("Nexus requirements"), so Vortex offers to install it and the page
lists it:

| Requirement | Link | Note for the requirement |
|---|---|---|
| Cyber Engine Tweaks | https://www.nexusmods.com/cyberpunk2077/mods/107 | Runs the whole mod. |

Plus Cyberpunk 2077 (PC). Nothing else: no redscript, TweakXL, ArchiveXL, Codeware or RED4ext.

## Install

**Vortex:** click **Mod Manager Download** (or drag the zip into Vortex). It installs and deploys with no prompts.
**By hand:** extract the zip into the game folder so that `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/init.lua`
exists. Either way, install Cyber Engine Tweaks first. In game, open the CET overlay and tick **Enabled** in the
WebSlinger window (it starts off every session).

## AI disclosure

The code was written with an AI model (Claude). No art is included yet (the logo and header come with C2WS-T58;
state there how they were made). Tick Nexus's "contains AI-generated content" option when uploading.

## Images

Upload these in the Images tab, in this order. Make the first one the primary image. C2WS-T58 makes the logo and
header and fixes this list; the screenshots are taken in game by the owner.

| File | Use | Caption |
|---|---|---|
| `PLACEHOLDER: assets/Logo.png` (not made yet, C2WS-T58) | Primary image | WebSlinger |
| `PLACEHOLDER: assets/Header.png` (not made yet, C2WS-T58) | Page header | |
| `PLACEHOLDER: screenshot 1` | Mid-swing between towers, the cable running from V's hand to the anchor | Swing |
| `PLACEHOLDER: screenshot 2` | A wall-run along a building face, camera tilted away from the wall | Wall-run |
| `PLACEHOLDER: screenshot 3` | Climbing a wall, looking up | Climb |
| `PLACEHOLDER: screenshot 4` | The CET overlay with the WebSlinger window and Peter Parker's text | Settings and Peter's text |

Once uploaded, right-click each screenshot on the mod page, copy its image address, and paste it over
`IMAGE_1_URL`, `IMAGE_2_URL`, `IMAGE_3_URL` and `IMAGE_4_URL` in the description below.

## Full description (BBCode)

```
[size=5][b]WebSlinger[/b][/size]
Marvel's Spider-Man 2 traversal for V in Night City: web-swinging, wall-runs, wall-jumps and a Mantis Blades wall-climb, all on the game's own Jump. Nothing to bind.

[img]IMAGE_1_URL[/img]

[size=5][b]How it works[/b][/size]
[list=1]
[*]Open the CET overlay and tick [b]Enabled[/b] in the WebSlinger window (it starts off every session).
[*]Jump, and while in the air look at a wall or ledge and tap [b]Jump[/b] again: a web shoots to exactly where the crosshair points, tugs you in, then swings you on a fixed-length rope.
[*]Tap [b]Jump[/b] any time to let go with your momentum. Tap it right at the bottom of the arc for a boosted release, then tap again mid-air to shoot the next web.
[*]Near a wall, Jump wall-runs along a wall at your side, or latches onto one you face, before it shoots a web.
[*]Mid-swing, glancing off a wall at speed starts a wall-run; hitting one head-on latches you onto it.
[*]On a wall, Jump is a wall-jump. Jump between two facing walls to chain them.
[/list]
[img]IMAGE_2_URL[/img]

[size=5][b]Features[/b][/size]
[list]
[*][b]A real swing:[/b] a pendulum on a rope that never stretches, so the arc keeps its speed through the bottom instead of reeling you into the wall. Steer with the camera.
[*][b]Direct aim:[/b] the web goes where the crosshair points, out to 45 m. If the crosshair misses, an auto-anchor looks above and ahead along your travel; open sky still misses, there is no invisible sky web.
[*][b]Ground skim:[/b] a low arc shortens the web so V skims the street instead of landing; a fast touch slides along the ground.
[*][b]Swing boost:[/b] let go within 30 degrees of the bottom of the arc and V leaves with extra forward speed and lift.
[*][b]Wall-run:[/b] up to 3 seconds along a wall, with the camera tilting away from it. Hold back to brake. Ends when the wall does.
[*][b]Mantis Blades wall-climb:[/b] climb up, down and sideways with the movement keys, mantle over the top, let go at an edge. No fall damage while on the wall, and no cyberware required.
[*][b]Wall-jump:[/b] jump off a climb or a wall-run; the next wall you fly into catches you, and facing walls chain.
[*][b]Look and feel:[/b] a glowing cable from V's hand to the anchor, a wider FOV as you speed up, an eased camera tilt on wall-runs, and a short shake and FOV punch on a latch or wall-jump.
[*][b]A text from Peter Parker:[/b] a phone-style message on screen, sent from the overlay, explaining the moves, with genuine lines from Spider-Man (2002).
[*][b]Every setting is a slider:[/b] swing gravity, boost, skim, wall-run speed and length, climb speed, cable look and more, in the CET overlay.
[*][b]Safe:[/b] FOV, camera tilt and the climb's no-fall-damage flag always return to normal on exit, when you untick Enabled, and when the mod unloads. Nothing is saved with your game.
[/list]
[img]IMAGE_3_URL[/img]

[size=5][b]Known limitations[/b][/size]
[list]
[*]Jumping into a wall you face from the ground is meant to latch you onto it, and has been reported not to; latching head-on from a swing works.
[*]There is no Monowire or web model: the web is a drawn line from V's hand.
[*]The Peter Parker text is an on-screen message, not a real phone contact (that would need extra framework mods).
[*]Web zip, dive into swing, web wings and corner whip, the rest of Spider-Man 2's moves, are planned for 2.0.
[/list]

[size=5][b]Requirements[/b][/size]
[list]
[*]Cyberpunk 2077 (PC)
[*][url=https://www.nexusmods.com/cyberpunk2077/mods/107]Cyber Engine Tweaks[/url]
[/list]
Nothing else: no redscript, TweakXL, ArchiveXL, Codeware or RED4ext.

[size=5][b]Install[/b][/size]
[list=1]
[*][b]Vortex:[/b] Mod Manager Download. It installs and deploys on its own, no prompts. [b]Manual:[/b] extract the zip into your Cyberpunk 2077 folder (it contains [i]bin[/i]).
[*]Start the game, open the CET overlay, and tick [b]Enabled[/b] in the WebSlinger window. It starts off each session.
[*]Press [b]Send Peter Parker intro text[/b] in the window for a quick guide in Peter's own words.
[/list]
Uninstall in Vortex, or delete [i]bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger[/i].

[img]IMAGE_4_URL[/img]

[size=5][b]Shout outs[/b][/size]
[list]
[*][b]Insomniac Games[/b] and [b]Marvel's Spider-Man 2[/b] for the traversal this recreates.
[*][b]CD PROJEKT RED[/b] for Cyberpunk 2077, and the Cyber Engine Tweaks team for making this possible.
[*]Peter Parker's quoted lines are from the film Spider-Man (2002); each is listed with its source in the mod's design notes.
[*]Code written with an AI model (Claude).
[/list]

Made by MindAttic. This is an unofficial fan mod.
```

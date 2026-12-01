# Code ledger: Mods.Cyberpunk2077.WebSlinger

Every tracked source file and the ticket in this repo's tree that accounts for it (MAT-T484; method:
`mindattic-agent-standard/docs/build-up.md`). Regenerate with
`tickets ledger Mods.Cyberpunk2077.WebSlinger`. Rows marked `assigned`
are written by agents and kept on regeneration; a folder row (ending in `/`) covers every file under it.

**Accounted: 1 of 1 files (100%).** Unseated: 0. Unaccounted: 0.

## Assigned

| Path | Ticket | How | Note |
|---|---|---|---|
| `bin/x64/plugins/cyber_engine_tweaks/mods/WebSlinger/init.lua` | C2WS-T84 | assigned | The whole mod (2,797 lines) serving all three epics; the ledger's source pattern skips bin/, so it is seated here by hand; its event handlers are built membrane C2WS-T80 |
| `tools/package.ps1` | C2WS-T16 | assigned | Builds the Vortex zip named from init.lua's version; a drifted fork of ShootDodge's (R14, no owner repo, R35) |

## Every file

| Path | Status | Ticket | From | Other tickets in its history |
|---|---|---|---|---|
| `tools/package.ps1` | accounted | C2WS-T16 | assigned |  |

# Source and tests

[ReaFMOD](../README.md) · [Tutorials](README.md)

## Source

The scripts run in REAPER and FMOD Studio without a separate build.

| File | Role |
| --- | --- |
| [ReaFMOD.lua](../ReaFMOD/ReaFMOD.lua) | Entry point in REAPER |
| [ui.lua](../ReaFMOD/lib/ui.lua), [list.lua](../ReaFMOD/lib/list.lua) | Window, menus and search |
| [core.lua](../ReaFMOD/lib/core.lua) | Project state, presets and rendering |
| [plan.lua](../ReaFMOD/lib/plan.lua), [words.lua](../ReaFMOD/lib/words.lua) | Row types, wildcards and the render plan |
| [session.lua](../ReaFMOD/lib/session.lua), [wav.lua](../ReaFMOD/lib/wav.lua) | REAPER render settings and WAV timing |
| [bridge.lua](../ReaFMOD/lib/bridge.lua), [bridge.eel](../ReaFMOD/lib/bridge.eel) | Connection to the local FMOD Studio Script Server at `127.0.0.1:3663` |
| [fmod.js](../ReaFMOD/lib/fmod.js) | Project queries and edits in FMOD Studio |
| [report.lua](../ReaFMOD/lib/report.lua) | Issue drafts for GitHub |

## Tests

The Windows tests use Python 3, REAPER 7 (x64) and FMOD Studio 2.03.13 or 2.04.01 in their default installation folders. They run with separate test projects. The [test runner](../tests/run.py) backs up and restores FMOD Studio settings. Close FMOD Studio first. The runner exits if Studio is already open.

```sh
cd tests
python run.py app_first 2.04.01
python run.py tutorials 2.04.01 --hidden
```

Both commands should report `0 failed`. The `tutorials` test compares the mappings with the **Rows** blocks, checks the resulting FMOD projects and builds the banks. With `--hidden`, it adds rows programmatically. The `menu` test covers the items in **+ Add**.

Setting `HIDDEN=1` runs window tests on a hidden desktop. The `clicks` test requires the mouse.

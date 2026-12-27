# ReaFMOD

Render from REAPER straight into FMOD Studio events.

REAPER's render settings decide which files exist. Wildcards decide where they go in FMOD: events, audio tracks, instruments, markers, loop regions, parameters, buses. If you know ReaWwise, you know the idea.

![Three REAPER tracks and three regions become one event with three Multi Instruments at their own times](docs/images/layers.png)

## Start

1. Open your project in FMOD Studio and in REAPER.
2. Run `ReaFMOD.lua` in REAPER.
3. Set what to render in REAPER's own render settings, as always.
4. Press **Render to FMOD**.

You begin with one row, `Event`, and get one event per file. Change its name to change the events: `SFX/$region` makes one event per region in the folder `SFX`, with all files of that region in it.

Press **+ Add** for the next thing. It lists what FMOD has at that place, so anything FMOD can hold can be a row. The bottom half always shows what you will get.

## How rows work

- **A wildcard splits.** `$track` in an Audio Track row makes one track per REAPER track.
- **The same name joins.** Three files that give the same event name end up in one event, as a Multi Instrument.
- **A row only sees what it can use.** Destination Markers see REAPER's markers, Loop Regions see REAPER's regions, Tempo Markers see REAPER's tempo map, and the rest sees the rendered files.

These three are about time. `$start` is REAPER's own, `$position` and `$tempo` come from ReaFMOD:

| Wildcard | In | Gives |
| --- | --- | --- |
| `$position` | Position | where the sound starts inside its region, so layers keep their timing |
| `$start` | Position | where the file starts in the project, so files become a timeline |
| `$tempo` | Tempo Marker | REAPER's tempo and time signature changes |

All other wildcards are REAPER's.

![A music event with markers, conditional loop regions and volume automation per track](docs/images/music.png)

## Rendering again

Render as often as you like. ReaFMOD updates the audio and keeps your work in FMOD:

- Events you renamed or moved are still found.
- A setting you changed in FMOD stays as you set it.
- An instrument, marker or sound you deleted inside an event stays deleted.
- ReaFMOD never deletes anything in FMOD.
- Files whose audio did not change are not written, which keeps Perforce and Git quiet.

ReaFMOD does not save the FMOD project. Look at the result, then save it yourself.

## You need

- REAPER 7 with [ReaImGui](https://github.com/cfillion/reaimgui) (through ReaPack)
- FMOD Studio 2.03 or 2.04. From 2.03.14 on, turn on the Script Server in FMOD's preferences.

Tested on Windows with REAPER 7.86 and FMOD Studio 2.03.13 and 2.04.01. macOS is not tested yet.

## Good to know

- `$position` reads the rendered audio and needs WAV files.
- Settings that are a list in FMOD, such as Stealing, take the number of the entry for now.
- A region or marker is followed when you move it. A new name in an Event row makes a new event.
- An event can never play itself through Event Instruments. ReaFMOD leaves such a row out and tells you, because FMOD Studio crashes on it.

## Tests

The tests drive the real REAPER and the real FMOD Studio on Windows, with their own settings and projects:

```
cd tests
python run.py app_first 2.04.01
python run.py menu 2.04.01
```

`menu` builds every single thing **+ Add** offers and checks that FMOD accepts it. Close FMOD Studio first; the tests refuse to run while it is open.

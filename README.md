# ReaFMOD

**A REAPER script that renders straight into FMOD Studio events.**

REAPER's render settings decide which files exist. Wildcards decide where they go in FMOD: events, sheets, audio tracks, instruments, markers, loop regions, buses. If you know ReaWwise, you know the idea.

![Three REAPER tracks and three regions become one event with three Multi Instruments at their own times](docs/images/tutorials/layers-2.png)

## Install

In REAPER, choose **Extensions > ReaPack > Import repositories…** and paste this address:

```
https://github.com/thareeqroshan/ReaFMOD/raw/main/index.xml
```

Then install **ReaFMOD** and **ReaImGui** from **Extensions > ReaPack > Browse packages…**, and restart REAPER.

From FMOD Studio 2.03.14 on, also turn on **Edit > Preferences… > Interface > Enable Script Server** and restart FMOD Studio.

[Every step in detail](docs/install.md), also without ReaPack.

## Tutorials

The first six start from an [example session](examples) and end with a finished event. The last one saves your setup for the next project.

1. [Footsteps with variations](docs/variations.md)
2. [A jump in layers](docs/layers.md)
3. [One footstep event for every surface](docs/surfaces.md)
4. [Music that follows the game](docs/music.md)
5. [A car engine](docs/engine.md)
6. [A bus and a bank for your event](docs/mixer.md)
7. [Presets for your next project](docs/presets.md)

To look things up: [Rows and wildcards](docs/rows.md) and [Troubleshooting](docs/help.md). **Help** in the window brings you here too.

Something wrong, or something missing? Choose **Help > Report a problem…** or **Request a feature…** in the window, or [write it here](https://github.com/thareeqroshan/ReaFMOD/issues).

## How it works

1. Open your project in FMOD Studio and in REAPER, and run **ReaFMOD** from REAPER's action list.
2. Set what to render in REAPER's own render settings, as always.
3. **Event** says where your events go in FMOD and what they are called: `Player/$region` makes one event per region, in the folder `Player`. The box shows the folder in front of the name. Click it to choose one of yours.
4. Press **+** for the next thing, in the same order as in FMOD: an event has a timeline, parameter sheets or an action sheet, a sheet has tracks, and a track has instruments. Stop where you have what you need. The event alone works too.
5. Look at **Preview**. Every line shows if it is **New**, **Updated** or **Unchanged**, and what will be different.
6. Press **Render to FMOD**.

These rows make footsteps that follow the surface. The parameter and its labels come from the names in REAPER:

```text
Event                       Player/Footsteps
  Timeline
    Audio Track             $track
      Multi Instrument
        Parameter Condition Surface = $track
```

![A music event with markers, conditional loop regions and volume automation per track](docs/images/tutorials/music-2.png)

## Presets

A preset keeps the rows together with REAPER's render settings. Make one for footsteps and one for music. Choosing it switches both, and you only have to press **Render to FMOD**.

![The list of presets, with Footsteps, which is modified in this project, and Music](docs/images/tutorials/presets-1.png)

- Every REAPER project on your computer has the same list.
- Each project remembers its own changes. The preset itself changes only when you press **Save**.

[How to use presets](docs/presets.md)

## Render as often as you like

ReaFMOD updates the audio and keeps your work in FMOD:

- Events you renamed or moved are still found.
- A setting you changed in FMOD stays as you set it.
- Effects, modulation, automation and everything else you add in FMOD stays as it is.
- An instrument, marker or sound you deleted inside an event stays deleted.
- New rows can move the sounds to another sheet, track or instrument. Everything you set on them comes along.
- ReaFMOD never deletes a sound, an event or anything you made in FMOD.
- An audio file is replaced only when the new one is complete, so a full disk or a lost connection breaks nothing.
- Files whose audio did not change are not written, which keeps Perforce and Git quiet.

ReaFMOD does not save the FMOD project. Look at the result, then save it yourself.

## You need

- REAPER 7 with [ReaImGui](https://github.com/cfillion/reaimgui)
- FMOD Studio 2.03 or 2.04

Tested on Windows with REAPER 7.86 and FMOD Studio 2.03.13 and 2.04.01. macOS is not tested yet.

## Good to know

- To keep the timing of layers, ReaFMOD reads the rendered audio. This needs WAV files.
- ReaFMOD brings the sounds to the right place in FMOD and keeps them up to date. Mixing and effects are your work in FMOD Studio, where you can hear them.
- Your rows are saved in the REAPER project. Everybody who opens it has the same setup, also without your presets.
- A region or marker is followed when you move or rename it. A new name in an Event row makes a new event.

## What is inside

Everything is a readable script. There is nothing to compile and no DLL.

| File | Does |
| --- | --- |
| `ReaFMOD.lua` | Starts it |
| `lib/ui.lua`, `list.lua` | The window, and what its lists offer |
| `lib/core.lua`, `plan.lua`, `session.lua`, `wav.lua`, `words.lua` | Reads REAPER's render settings, keeps the rows and presets, turns rows into a plan, renders |
| `lib/report.lua` | Puts together the text when you report a problem. It sends nothing: your browser opens GitHub with it |
| `lib/bridge.eel` | Connects to FMOD Studio on your own computer (127.0.0.1, port 3663). It is written in EEL2 because REAPER gives Lua no network access |
| `lib/fmod.js` | Runs inside FMOD Studio, which only understands JavaScript |

## Tests

The tests drive the real REAPER and the real FMOD Studio on Windows, with their own settings and projects:

```
cd tests
python run.py app_first 2.04.01
python run.py tutorials 2.04.01 --hidden
```

`menu` makes everything **+ Add** offers and checks that it is in FMOD. `tutorials` does every tutorial and compares the result in FMOD. Close FMOD Studio first; the tests refuse to run while it is open. With `HIDDEN=1` in the environment, the tests of the window run on a hidden desktop too and do not get in your way. Only `clicks` needs the real mouse.

## License

[MIT](LICENSE). Use it, change it and share it, also at work.

REAPER is a trademark of Cockos Incorporated. FMOD is a trademark of Firelight Technologies Pty Ltd. ReaFMOD is an independent tool and is not made or supported by either of them.

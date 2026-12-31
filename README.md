# ReaFMOD

A tool to help iterate on audio content from REAPER to FMOD.

[Video · 1 min](https://thareeqroshan.com/tools/reafmod/) · [Installation](docs/install.md) · [Examples](docs/README.md) · [Rows and wildcards](docs/rows.md) · [Troubleshooting](docs/help.md)

![ReaFMOD preview of a jump with three tracks and three variations per track](docs/images/tutorials/layers-2.png)

<a id="install"></a>

## Installation

Requires REAPER 7, [ReaImGui](https://github.com/cfillion/reaimgui) and FMOD Studio 2.03 or 2.04.

1. In REAPER, open **Extensions → ReaPack → Import repositories…** and paste the repository URL.

   ```text
   https://github.com/thareeqroshan/ReaFMOD/raw/main/index.xml
   ```

2. In **Browse packages…**, install **ReaFMOD** and **ReaImGui**. Click **Apply** and restart REAPER.
3. In FMOD Studio 2.03.14 or later, turn on **Edit → Preferences… → Interface → Enable Script Server** and restart Studio.
4. Open a saved project in FMOD Studio. In REAPER, run **ReaFMOD** from **Actions → Show action list…**.

[Manual installation](docs/install.md#without-reapack) · [ReaPack](https://reapack.com)

Tested on Windows with REAPER 7.86 and FMOD Studio 2.03.13 and 2.04.01. Untested on macOS.

## Rendering

REAPER’s render settings determine which files to export. ReaFMOD’s rows map those files to FMOD events, tracks and instruments.

In the [jump session](docs/layers.md), three regions share the name `jump`. Each has a whoosh, cloth movement and a landing. These rows group the nine files into one event with three tracks.

```text
Event                       Player/$region
  Timeline
    Audio Track             $track
```

**Preview** shows the planned changes. **Render to FMOD** applies them. Save the project in FMOD Studio to keep the changes.

## Re-rendering

Changing the cloth sound in REAPER and rendering again updates the audio in the same event. The mix, effects and automation stay in FMOD. Unchanged audio files stay untouched on disk.

Changing the event path in a ReaFMOD row creates a new event. Renaming or moving the event in FMOD Studio keeps the link.

[Re-rendering reference](docs/rows.md#re-rendering) · [Presets](docs/presets.md)

## Examples

[Example sessions](docs/README.md#get-the-example-sessions) include the audio and REAPER render settings.

| Session | Example |
| --- | --- |
| Footsteps | [One event per surface](docs/variations.md) or [one event with a Surface parameter](docs/surfaces.md) |
| Jump | [Layer timing](docs/layers.md) and [bus routing and bank assignment](docs/mixer.md) |
| Music | [Loops, markers and volume automation](docs/music.md) |
| Engine | [Crossfades between loops by RPM](docs/engine.md) |

## Development

[Source and tests](docs/development.md) · [Issues](https://github.com/thareeqroshan/ReaFMOD/issues) · [Reporting a problem](docs/help.md#reports)

## License

[MIT](LICENSE)

REAPER is a trademark of Cockos Incorporated. FMOD is a trademark of Firelight Technologies Pty Ltd. ReaFMOD is an independent tool and is not made or supported by either company.

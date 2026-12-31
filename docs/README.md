# ReaFMOD tutorials

[Installation](install.md) · [Rows and wildcards](rows.md) · [Troubleshooting](help.md)

| Tutorial | REAPER session | FMOD Studio |
| --- | --- | --- |
| [1. Footstep variations](variations.md) | Footsteps | Three events, one per surface |
| [2. Layered jumps](layers.md) | Jump | One event with three layers |
| [3. Footstep surfaces](surfaces.md) | Footsteps | One event with a Surface parameter |
| [4. Adaptive music](music.md) | Music | Conditional loops, markers and volume automation |
| [5. Engine loops](engine.md) | Engine | Crossfades controlled by RPM |
| [6. Routing](mixer.md) | Jump | Output bus and bank assignment |
| [7. Presets](presets.md) | Footsteps and Music | Reusable mappings and render settings |

## Get the example sessions

[Download the repository ZIP](https://github.com/thareeqroshan/ReaFMOD/archive/refs/heads/main.zip) and extract it. Each folder under [examples](../examples) contains a REAPER project, audio files and saved render settings. The example sounds are free to use.

1. In FMOD Studio, create an empty project with **File → New** and save it.
2. Open the example `.RPP` file in REAPER.
3. Run **ReaFMOD** from **Actions → Show action list…**.

## Rows

REAPER’s render settings define the files. Each row in ReaFMOD defines where those files go in FMOD Studio.

For example, the Footsteps session has twelve regions. In the **Event** row, `Footsteps/$region` groups them by surface. Four recordings of grass go to `Footsteps/grass`.

**+ Add** adds a row to the event. The **+** on an existing row adds a child, such as an instrument on a track.

**Preview** shows the planned changes. **Render to FMOD** applies them. Save both projects after rendering. FMOD Studio stores the events, and REAPER stores the rows and their links to FMOD.

# Tutorials

New here? [Install ReaFMOD](install.md) first. It takes a few minutes.

The first six start from an example session and end with a finished event in FMOD Studio. The last one saves your setup for the next project. They build on each other, but you can start anywhere.

| | Tutorial | You learn |
| --- | --- | --- |
| 1 | [Footsteps with variations](variations.md) | Events, folders, Multi Instruments |
| 2 | [A jump in layers](layers.md) | The Timeline, audio tracks, keeping REAPER's timing, rendering again |
| 3 | [One footstep event for every surface](surfaces.md) | Parameters, labels, conditions |
| 4 | [Music that follows the game](music.md) | Loop regions, markers, volume automation |
| 5 | [A car engine](engine.md) | Parameter sheets, crossfades, loops |
| 6 | [A bus and a bank for your event](mixer.md) | Output buses, banks, searching in FMOD |
| 7 | [Presets for your next project](presets.md) | Saving rows and render settings, using them in every project |

To look things up: [Rows and wildcards](rows.md) and [Something is not working](help.md).

## Get the example sessions

[Download this zip](https://github.com/thareeqroshan/ReaFMOD/archive/refs/heads/main.zip), unpack it, and open the folder `examples`. Every session there is ready to render. All sounds were made for these tutorials, and you may use them as you like.

For FMOD, use a new, empty project: **File > New**, then save it once.

## The idea in one minute

1. **REAPER's render settings decide which files exist.** You set them like you always do.
2. **Rows decide what those files become in FMOD.** You start with one row, `Event`, and add one thing at a time with **+**, in the same order as in FMOD: event, sheet, track, instrument.
3. **A box says where something goes and what it is called.** The folder is in front of the name. Click it to see the folders you have in FMOD.
4. **Wildcards do the sorting.** `$region` in the Event row makes one event for each region name. Files that give the same name end up in the same event.
5. **A preset keeps all of it for the next time**, the rows and the render settings.

**Preview**, in the bottom half of the window, always shows what you will get. Nothing changes in FMOD until you press **Render to FMOD**.

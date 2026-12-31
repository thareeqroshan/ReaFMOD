# Rows and wildcards

[← Tutorials](README.md)

## Three rules

1. **A wildcard splits.** `$track` in an Audio Track row creates one track per REAPER track.
2. **The same name joins.** Files with the same name go to the same place.
3. **A row uses only what applies to it.** Markers use REAPER's markers, regions use REAPER's regions, and all other rows use the rendered files.

## The status of a row

The end of a row shows its result before you render:

| Status | Meaning |
| --- | --- |
| `New`, `3 new` | Not in FMOD yet. Rendering creates it |
| `In FMOD`, `3 in FMOD` | Already in FMOD, and used as it is |
| `New: wood` | A new label for an existing parameter |
| `Named differently` | The sounds are already in this event, on a track with another name. Hover over the text to see which one |
| `Removed in FMOD` | Deleted in FMOD Studio. Rendering does not add it again |
| `Full range` | Every sound covers the full range of the parameter sheet, so they all play together. Add a **Position** to place each sound separately |
| `0 tracks` in yellow | No file matches. Check the wildcard |
| Red text | The row has an error. The message at the bottom of the window explains it, and **Render to FMOD** is available again when it is resolved |

**Preview** shows the status of every event and track: **New**, **Updated**, **Unchanged** or **Removed in FMOD**. It also lists the changes, for example `Crossfade: 200 → 500`, and the settings that stay as they are in FMOD, for example `Position kept`.

## Typing in a box

Click into a box to open its list. It shows matching names from your FMOD project, and wildcards with their results for your files.

- Type a name and press Enter. If it is not in FMOD yet, the list shows **New**.
- The list also finds existing names. Click one, or use the arrow keys and Enter.
- You can mix text and wildcards: type `Step-$` and choose, or type `$track-7`. The list shows the result.

## Where things go

Events, parameters and banks are in folders in FMOD, and a bus is in another bus. The box shows this folder in front of the name, with a folder icon.

- Click the folder to choose another one. The list shows the folders in your FMOD project, as in FMOD's own browser. The arrow in front of a folder shows what is in it.
- Type to search all folders. For a new one, type its name, such as `Player` or `Player/Steps`.
- You can also type it in front of the name: `Player/Grass`. The folder goes to its place as soon as you type the `/`.
- Only the icon means **No folder**.
- Wildcards work here too: `SFX/$parenttrack` makes a folder for each parent track.
- A long folder is shortened: `…/Steps`. Point at it to see all of it.

Some folders are there already, in grey, and you do not have to choose them:

| In | A new one goes |
| --- | --- |
| a parameter | into the same folder as its event. When you choose another folder for the event, the parameter goes along, until it is in FMOD |
| **Output Bus** | into the **Master Bus** |

If a parameter, a bus or a bank with this name is in your project, ReaFMOD uses it where it is, and the box shows its folder. For another one with the same name, choose a folder yourself. ReaFMOD never moves anything. When you rename or move something in FMOD, it finds it there.

**Audio files** go into the folder of their event, inside FMOD's Assets: the files of `Player/Jump` go into `Assets/Player`. A file that the event plays already is replaced where it is. Files that no row uses do not go into FMOD. If the file name in REAPER's render settings has a folder, this one counts.

## The order of rows

Rows have the same order as things in FMOD: an event has sheets, a sheet has tracks, and a track has instruments.

```text
Event
  Timeline, Parameter Sheet or Action Sheet
    Audio Track
      Instrument
        Position, Parameter Condition, Loop
```

- An event can have several sheets. The same track name on two sheets is the same track, as in FMOD.
- An **Action Sheet** has no tracks, so its instruments are directly in it.
- **You can stop early.** An **Event** row alone puts its files on the Timeline. A sheet or a track without an instrument row gets a Single Instrument for one file, and a Multi Instrument for several.

| Press | To add |
| --- | --- |
| **+ Add** | something to the last event, or another event |
| the small **+** in a row | what comes next in this row |

Type to search. The search also finds things in your FMOD project by their name: `foot` finds the bus `SFX/Footsteps`, and choosing it makes a finished **Output Bus** row. **×** removes a row and everything in it.

The names are FMOD's own. What is not in the list, such as effects, modulation or the settings of an instrument, you add in FMOD Studio. It stays when you render again.

## All rows

| Row | In | Its box | What it does |
| --- | --- | --- | --- |
| **Event** | | `$region` | One event per name. The folder is in front of the name |
| **Timeline** | Event | | The sounds start at a time |
| **Parameter Sheet** | Event | a parameter, such as `RPM` | The sounds start at a value of this parameter. If it is not in FMOD yet, ReaFMOD makes it, with the labels or the range that the rows need |
| **Action Sheet** | Event | `Concurrent` or `Consecutive` | The sounds play together, or one after the other, as soon as the event starts |
| **Output Bus**, **Bank** | Event | a name | Uses the one in FMOD, or makes it. `SFX/Steps` is the bus `Steps` in the bus `SFX` |
| **Audio Track** | Timeline, Parameter Sheet | `$track` | One track per name |
| **Loop Region** | Timeline | `$region` | One per region in REAPER. A name without a wildcard makes one around the whole event |
| **Destination Marker** | Timeline | `$marker` or `$region` | One per marker, or one at the start of each region |
| **Tempo Marker** | Timeline | `$tempo` | REAPER's tempo and time signature changes |
| **Crossfade** | Parameter Sheet | a number, such as `500` | How far each sound goes on into the next one, while they fade into each other |
| **Single Instrument** | Audio Track, Action Sheet | a name, or nothing | One instrument per file |
| **Multi Instrument** | Audio Track, Action Sheet | a name, or nothing | One instrument per name, with all its files in the playlist |
| **Scatterer Instrument** | Audio Track | a name, or nothing | The same as a scatterer |
| **Programmer Instrument** | Audio Track, Action Sheet | a name, or nothing | A placeholder. Your code chooses the sound |
| **Volume Automation** | Audio Track | a parameter, such as `$track_Volume` | Fades the track from silent to full over the parameter |
| **Position** | an instrument on the Timeline | `$position`, `$start` or a number | Where it starts, in seconds. You need it only for another place than in REAPER |
| **Position** | an instrument on a parameter sheet | `$region`, `$track`, `1000` or `1000 to 3000` | Where it starts on the parameter. It goes on until the next one starts, or fills the space of its label. Without a Position it covers the whole sheet |
| **Parameter Condition** | an instrument, a Loop Region | `Surface = $track`, `Surface = grass`, `RPM = 1000 to 3000` | When it is active |
| **Loop** | an instrument | `on` or `off` | Loops the instrument |
| **File Filter** | any row from the Event down | `*_loop` | Limits the row to files with this name. `*` matches any text |

A **Position** or a **Parameter Condition** with a wildcard creates a separate instrument for every value.

## Wildcards

Type `$` in a box to choose one. The list shows the result of each one for your files.

All of REAPER's render wildcards work, such as `$region`, `$track`, `$parenttrack`, `$item`, `$regionnumber` and `$project`. ReaFMOD adds these:

| Wildcard | In | Result |
| --- | --- | --- |
| `$position` | Position | the time of the first sound inside its region, so layers keep their timing |
| `$start` | Position | the time in the project |
| `$tempo` | Tempo Marker | every tempo and time signature change |

You can mix text and wildcards: `SFX/$parenttrack/$region`.

## Presets

A preset is the rows together with REAPER's render settings. Make one for each kind of export, such as footsteps and music. Choosing it changes both, so you only have to press **Render to FMOD**. [Tutorial 7](presets.md) shows it step by step.

- **Save preset as…** is in the list at the top of the window. Every REAPER project on your computer has the same list.
- You can change the rows after choosing a preset. The change stays in this project, also when you choose another preset and come back. The list shows **Modified**.
- **Save** puts your change into the preset. Projects that use it keep the rows they have until you choose the preset there again.
- **Revert to saved** discards your changes in this project.
- **No preset** has the rows that you did not save as a preset.
- **This project only** means that the project uses a preset that is not in your list, because it is from another computer or was deleted. Its rows are complete. **Save preset as…** adds it to your list.
- **×** deletes a preset. FMOD is not affected.

A preset does not know which tracks, items or regions are selected in a project, or the **Region Render Matrix**. You choose those in every project.

The presets are in the file `ReaFMOD presets.json`, in REAPER's resource folder.

## What happens when you render again

| You did this in FMOD | ReaFMOD |
| --- | --- |
| Renamed an event or track, or moved an event to another folder | finds it there and updates its audio |
| Renamed or moved a parameter, bus, bank or audio file | uses it where it is now |
| Changed a setting that a row also sets | keeps yours |
| Added anything by hand | leaves it alone |
| Deleted an instrument, marker or sound inside an event | does not bring it back while your rows stay the same |
| Deleted a whole event | makes it again |

| You did this in REAPER | ReaFMOD |
| --- | --- |
| Changed the sound | replaces the audio file |
| Changed nothing | does not write the file, so Perforce and Git see no change |
| Moved a region, marker or layer | moves it in FMOD |
| Added a region or track | adds what your rows say, also new labels |
| Changed the text in an Audio Track or instrument row | renames what it made |
| Added rows that put sounds on another sheet, track or instrument | moves the sounds there, with everything you set on them. Its own tracks and instruments that are empty after that go away |
| Removed rows, so that they say less | leaves the sounds where they are |
| Changed the folder or the name in an Event row | makes new events there. The old ones stay until you delete them in FMOD |
| Deleted a region or track | leaves the old one in FMOD. ReaFMOD never deletes a sound or an event |

Your rows are saved in the REAPER project. Everybody who opens it has the same setup, also without your presets.

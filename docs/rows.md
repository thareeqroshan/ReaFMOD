# Rows and wildcards

[← Tutorials](README.md)

## Three rules

1. **A wildcard splits.** `$track` in an Audio Track row makes one track per REAPER track.
2. **The same name joins.** Files that give the same name end up in the same place.
3. **A row only sees what it can use.** Markers see REAPER's markers, regions see REAPER's regions, and the rest sees the rendered files.

## What a row says

The end of a row tells you what it gives, before you render:

| It says | That is |
| --- | --- |
| `New`, `3 new` | not in FMOD yet. ReaFMOD makes it |
| `in FMOD`, `3 in FMOD` | there already. ReaFMOD uses it |
| `+ wood` | a new label for a parameter that is there |
| `0 tracks` in yellow | nothing fits. Look at the wildcard |
| a few red words | the row cannot work like this. The sentence at the bottom says why, and **Render to FMOD** waits until it is fixed |

**Preview** says the same for every event and track: **New**, **Updated** or **No change**, and what will be different, for example `Max Instances: 3 → 5` or `keeps your Volume`.

## Typing in a box

Click into a box and a list opens under it. It shows what fits there: names from your FMOD project, and wildcards with what they give for your files. What is selected in FMOD Studio, or used by this event, comes first.

- Type to search. Arrow keys and Enter choose, or click.
- A name that is not in FMOD yet is offered as **New**.
- You can mix text and wildcards: type `Step-$` and choose, or type `$track-7`. The list shows what comes out.

## Where events go

**Event Folder**, above the rows, is a folder in FMOD's Events browser. All your events go into it.

- Type a folder, such as `Player` or `Player/Steps`. ReaFMOD makes it if it is not there yet.
- Click into the box to choose one of your folders. The folder you have selected in FMOD Studio is at the top of the list.
- Leave it empty for the top level.
- Wildcards work here too: `SFX/$parenttrack` makes a folder for each parent track.

The **Event** row can go deeper: with `Player` as the Event Folder, `Steps/$region` puts the events into `Player/Steps`. To put one Event row somewhere else, start it with `event:/`, as in FMOD: `event:/UI/$region` ignores the Event Folder.

## Adding rows

| Press | To add |
| --- | --- |
| **+ Add** | something to the last event, or another event, bus, bank or parameter to the project |
| the small **+** in a row | something to this row |

Both show what FMOD Studio can hold in that place, without the settings the row already has. Type to search the whole list. The search also finds things in your FMOD project by their name: `foot` finds the bus `SFX/Footsteps`, and choosing it makes a finished **Output Bus** row. **×** removes a row and everything in it.

The names are FMOD's own. If you know what you would add in FMOD Studio, search for that.

## Common rows

| Row | Its box | What it does |
| --- | --- | --- |
| **Event** | `$region` | One event per name, in the Event Folder. `/` makes folders inside it |
| **Audio Track** | `$track` | One track per name |
| **Single Instrument** | a name | One instrument per file |
| **Multi Instrument**, **Scatterer Instrument** | a name | One instrument per name, with all its files in the playlist |
| **Event Instrument**, **Snapshot Instrument** | the name of one in FMOD | Plays it. An Audio Track that has only these gets no sounds, as long as another Audio Track takes them |
| **Programmer Instrument** | a name | A placeholder. Your code chooses the sound |
| **Position** | `$position`, `$start` or a number | Where instruments start, in seconds, or in the units of their parameter sheet. On an Audio Track you need it only for another place than in REAPER |
| **Parameter Condition** | `Surface = $track`, `Surface = grass`, `RPM = 1000 to 3000` | When an instrument, marker or loop region is active. In an Audio Track or Event row, it goes to all its instruments. The parameter gets the labels or the range it needs |
| **Parameter Sheet** | `RPM = $region`, `Surface = $track`, `RPM = 1000 to 3000` | Puts instruments on that parameter and not on the timeline. Each sound starts at its number and goes on until the next one starts, or fills the space of its label. The parameter gets the labels or the range it needs. Only `RPM` means that every sound covers the whole range |
| **Crossfade** | a number, such as `500` | How far each sound goes on into the next one on the parameter sheet, while they fade into each other. It is in the list behind **+** of the row that has the Parameter Sheet |
| **Parameter** | a name | Only to set more about a parameter, such as its **Initial Value** or **Seek Speed**. Conditions and sheets add theirs by themselves |
| **Labels** | `grass, stone, wood` or `$track` | Labels of a parameter. If it has labels already, new ones go to the end |
| **Loop Region**, **Transition Region** | `$region` | One per region in REAPER |
| **Destination Marker** | `$marker` or `$region` | One per marker, or one at the start of each region |
| **Tempo Marker** | `$tempo` | REAPER's tempo and time signature |
| **Volume Automation** | a parameter | Fades from silent to full over the parameter |
| **Output Bus**, **Bank**, **Tag** | a name | Uses the one in FMOD, or makes it. `SFX/Steps` is the bus `Steps` in the bus `SFX` |
| **Volume**, effects such as **Spatializer** | a number, or nothing | In an Event row they go to the Master track, in an Audio Track row to that track |
| **Random**, **LFO**, **AHDSR** | a setting such as `Pitch` | Moves that setting |
| **Only files named** | `*_loop` | This row uses only files with this name. `*` stands for anything |

You do not need an instrument row. Without one, a single file becomes a Single Instrument, and several become a Multi Instrument.

## Wildcards

Type `$` in a box to choose one. The list shows what each one gives for your files.

All of REAPER's render wildcards work, such as `$region`, `$track`, `$parenttrack`, `$item`, `$regionnumber` and `$project`. ReaFMOD adds these:

| Wildcard | In | Gives |
| --- | --- | --- |
| `$position` | Position | the time of the first sound inside its region, so layers keep their timing |
| `$start` | Position | the time in the project |
| `$length` | Length | the length of the file |
| `$tempo` | Tempo Marker | every tempo and time signature change |

You can mix text and wildcards: `SFX/$parenttrack/$region`.

## What happens when you render again

| You did this in FMOD | ReaFMOD |
| --- | --- |
| Renamed an event or track, or moved an event to another folder | finds it there and updates its audio |
| Changed a setting that a row also sets | keeps yours |
| Added anything by hand | leaves it alone |
| Deleted an instrument, marker or sound inside an event | does not bring it back |
| Deleted a whole event | makes it again |

| You did this in REAPER | ReaFMOD |
| --- | --- |
| Changed the sound | replaces the audio file |
| Changed nothing | does not write the file, so Perforce and Git see no change |
| Moved a region, marker or layer | moves it in FMOD |
| Added a region or track | adds what your rows say, also new labels |
| Changed the text in an Audio Track or instrument row | renames what it made |
| Changed the Event Folder or an event name | makes new events there. The old ones stay until you delete them in FMOD |
| Deleted a region or track | leaves the old one in FMOD. ReaFMOD never deletes anything |

Your rows are saved in the REAPER project. Everybody who opens it has the same setup.

In setups made before version 0.3, instruments start at 0 unless there is a **Position** row, as they always did there.

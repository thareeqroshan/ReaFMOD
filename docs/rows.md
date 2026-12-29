# Rows and wildcards

[← Tutorials](README.md)

## Three rules

1. **A wildcard splits.** `$track` in an Audio Track row makes one track per REAPER track.
2. **The same name joins.** Files that give the same name end up in the same place.
3. **A row only sees what it can use.** Markers see REAPER's markers, regions see REAPER's regions, and the rest sees the rendered files.

The number at the end of a row tells you what it gives: `3 events`, `12 instruments`. If the number is not what you expect, look at the wildcard. It turns yellow when a row gives nothing.

## Where events go

**Event Folder**, above the rows, is a folder in FMOD's Events browser. All your events go into it.

- Type a folder, such as `Player` or `Player/Steps`. ReaFMOD makes it if it is not there yet.
- Press **▾** to choose one of your folders. The folder you have selected in FMOD Studio is at the top of the list.
- Leave it empty for the top level.
- Wildcards work here too: `SFX/$parenttrack` makes a folder for each parent track.

The **Event** row can go deeper: with `Player` as the Event Folder, `Steps/$region` puts the events into `Player/Steps`. To put one Event row somewhere else, start it with `event:/`, as in FMOD: `event:/UI/$region` ignores the Event Folder.

## Adding rows

| Press | To add |
| --- | --- |
| **+ Add** | something to the last event, or another event, bus, bank or parameter to the project |
| the small **+** in a row | something to this row |

Both show what FMOD Studio can hold in that place, without the settings the row already has. Type to search the whole list. **×** removes a row and everything in it.

The names are FMOD's own. If you know what you would add in FMOD Studio, search for that.

## Common rows

| Row | Its box | What it does |
| --- | --- | --- |
| **Event** | `$region` | One event per name, in the Event Folder. `/` makes folders inside it |
| **Audio Track** | `$track` | One track per name |
| **Single Instrument** | a name | One instrument per file |
| **Multi Instrument**, **Scatterer Instrument** | a name | One instrument per name, with all its files in the playlist |
| **Programmer Instrument** | a name | A placeholder. Your code chooses the sound |
| **Position** | `$position`, `$start` or a number | Where instruments start, in seconds, or in the units of their parameter sheet |
| **Parameter** | a name | Adds the parameter to the event. Makes it if the project does not have it |
| **Labels** | `grass, stone, wood` | Makes it a labeled parameter. If it has labels already, new ones go to the end |
| **Parameter Condition** | `Surface = grass`, `RPM = 1000 to 3000` | When an instrument, marker or loop region is active |
| **Parameter Sheet** | a parameter | Puts instruments on that parameter and not on the timeline |
| **Loop Region**, **Transition Region** | `$region` | One per region in REAPER |
| **Destination Marker** | `$marker` or `$region` | One per marker, or one at the start of each region |
| **Tempo Marker** | `$tempo` | REAPER's tempo and time signature |
| **Volume Automation** | a parameter | Fades from silent to full over the parameter |
| **Output Bus**, **Bank**, **Tag** | a name, or **▾** to choose | Must be in FMOD already, or have its own row |
| **Random**, **LFO**, **AHDSR** | a setting such as `Pitch` | Moves that setting |
| **Only files named** | `*_loop` | This row uses only files with this name. `*` stands for anything |

You do not need an instrument row. Without one, a single file becomes a Single Instrument, and several become a Multi Instrument.

## Wildcards

Type `$` in a box, or press **▾**, to choose one. The list shows what each one gives for your first file.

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
| Renamed an event or moved it to another folder | finds it there and updates its audio |
| Changed a setting that a row also sets | keeps yours |
| Added anything by hand | leaves it alone |
| Deleted an instrument, marker or sound inside an event | does not bring it back |
| Deleted a whole event | makes it again |

| You did this in REAPER | ReaFMOD |
| --- | --- |
| Changed the sound | replaces the audio file |
| Changed nothing | does not write the file, so Perforce and Git see no change |
| Moved a region, marker or layer | moves it in FMOD |
| Added a region or track | adds what your rows say |
| Changed the Event Folder or an event name | makes new events there. The old ones stay until you delete them in FMOD |
| Deleted a region or track | leaves the old one in FMOD. ReaFMOD never deletes anything |

Your rows are saved in the REAPER project. Everybody who opens it has the same setup.

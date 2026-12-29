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

**Preview** says the same for every event and track: **New**, **Updated** or **No change**, and what will be different, for example `Crossfade: 200 → 500` or `keeps your Position`.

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
| **Event** | | `$region` | One event per name, in the Event Folder. `/` makes folders inside it |
| **Timeline** | Event | | The sounds start at a time |
| **Parameter Sheet** | Event | a parameter, such as `RPM` | The sounds start at a value of this parameter. If it is not in FMOD yet, ReaFMOD makes it, with the labels or the range that the rows need |
| **Action Sheet** | Event | `Concurrent` or `Consecutive` | The sounds play together, or one after the other, as soon as the event starts |
| **Output Bus**, **Bank** | Event | a name | Uses the one in FMOD, or makes it. `SFX/Steps` is the bus `Steps` in the bus `SFX` |
| **Audio Track** | Timeline, Parameter Sheet | `$track` | One track per name |
| **Loop Region** | Timeline | `$region` | One per region in REAPER. A name without a wildcard makes one around the whole event |
| **Destination Marker** | Timeline | `$marker` or `$region` | One per marker, or one at the start of each region |
| **Tempo Marker** | Timeline | `$tempo` | REAPER's tempo and time signature |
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
| **Only files named** | everywhere from the Event down | `*_loop` | This row uses only files with this name. `*` stands for anything |

A **Position** or a **Parameter Condition** with a wildcard gives every value an instrument of its own.

## Wildcards

Type `$` in a box to choose one. The list shows what each one gives for your files.

All of REAPER's render wildcards work, such as `$region`, `$track`, `$parenttrack`, `$item`, `$regionnumber` and `$project`. ReaFMOD adds these:

| Wildcard | In | Gives |
| --- | --- | --- |
| `$position` | Position | the time of the first sound inside its region, so layers keep their timing |
| `$start` | Position | the time in the project |
| `$tempo` | Tempo Marker | every tempo and time signature change |

You can mix text and wildcards: `SFX/$parenttrack/$region`.

## What happens when you render again

| You did this in FMOD | ReaFMOD |
| --- | --- |
| Renamed an event or track, or moved an event to another folder | finds it there and updates its audio |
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
| Changed the Event Folder or an event name | makes new events there. The old ones stay until you delete them in FMOD |
| Deleted a region or track | leaves the old one in FMOD. ReaFMOD never deletes a sound or an event |

Your rows are saved in the REAPER project. Everybody who opens it has the same setup.

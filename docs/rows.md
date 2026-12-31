# Rows and wildcards

[Tutorials](README.md) · [Troubleshooting](help.md) · [Re-rendering](#re-rendering)

A row maps rendered files to an object in FMOD Studio. A wildcard takes its value from REAPER. Files that resolve to the same event path share an event.

For example, the [Footsteps session](variations.md) has twelve regions with three distinct names.

| Event row | Result |
| --- | --- |
| `Player/Footsteps` | One event for all twelve files |
| `Player/$region` | Three events named `grass`, `stone` and `wood` |
| `Player/$region_$regionnumber` | Twelve events, one per region |

## The order of rows

```text
Event
  Timeline or Parameter Sheet
    Audio Track
      Instrument
  Action Sheet
    Instrument
  Output Bus
  Bank
```

**+ Add** adds a row to the last event or starts another event. The **+** on a row adds a child. **×** removes the row and its children from the mapping.

For a new event, an **Event** row alone places the audio on the Timeline. Without an explicit instrument row, one file becomes a Single Instrument and several files become a Multi Instrument.

Tracks with the same name on different sheets of an event refer to the same FMOD track. An Action Sheet holds instruments directly.

## Names and folders

Click a field to search the open FMOD project. Type `$` for the available wildcards and their values. The arrow keys and Enter select a match. A new name appears as **New**.

- A slash separates the folder from the name. In `Player/Jump`, the event is `Jump` and the folder is `Player`.
- The folder icon opens the folder list. A bare icon means **No folder**. Hovering over a shortened path shows the full path.
- A grey folder is the default. New parameters use the event’s folder. New output buses default to the **Master Bus**.
- A matching parameter, bus or bank keeps its existing location. An explicit folder distinguishes objects with the same name.
- Search in **+ Add** also accepts object names. Selecting the bus `SFX/Footsteps` adds an **Output Bus** row with that path.

New audio files normally use the event’s folder under FMOD’s `Assets` directory. For example, `Player/Jump` uses `Assets/Player`. Subfolders in REAPER’s render pattern also affect the destination. Existing audio files update in place. Files excluded by all rows stay out of FMOD.

## All rows

### Events and sheets

| Row | Parent | Example | Result |
| --- | --- | --- | --- |
| **Event** | — | `Player/$region` | One event per distinct path |
| **Timeline** | Event | — | Instruments positioned in time |
| **Parameter Sheet** | Event | `RPM` | Instruments positioned by parameter value |
| **Action Sheet** | Event | `Concurrent` or `Consecutive` | Instruments play together or in sequence |
| **Output Bus** | Event | `SFX/Steps` | Routes to the Steps bus under SFX |
| **Bank** | Event | `Player` | Assigns the event to the Player bank |

ReaFMOD creates missing parameters, buses and banks. New parameters take their labels or numeric range from the rows that use them.

### Tracks and timeline logic

| Row | Parent | Example | Result |
| --- | --- | --- | --- |
| **Audio Track** | Timeline or Parameter Sheet | `$track` | One track per name |
| **Loop Region** | Timeline | `$region` | One loop per region. A fixed name creates one loop over the event, or a one-second loop if the event has no defined end. |
| **Destination Marker** | Timeline | `$marker` or `$region` | One marker per REAPER marker or region start |
| **Tempo Marker** | Timeline | `$tempo` | Tempo and time signature changes |
| **Crossfade** | Parameter Sheet | `500` | Overlap between adjacent instruments, in parameter units |
| **Volume Automation** | Audio Track | `$track_Volume` | A parameter per track, from silent (0) to full level (1) |

### Instruments

Instrument names are optional.

| Row | Parent | Result |
| --- | --- | --- |
| **Single Instrument** | Audio Track or Action Sheet | One instrument per file |
| **Multi Instrument** | Audio Track or Action Sheet | Files with the same resolved name share a playlist |
| **Scatterer Instrument** | Audio Track | One scatterer per name, with the matching files in its playlist |
| **Programmer Instrument** | Audio Track or Action Sheet | A placeholder for audio supplied by game code |

### Position, conditions and filters

| Row | Parent | Example | Result |
| --- | --- | --- | --- |
| **Position** | Timeline instrument | `$position`, `$start` or `0.5` | Start time in seconds |
| **Position** | Parameter Sheet instrument | `$region`, `$track` or `1000 to 3000` | A label, start value or explicit range |
| **Parameter Condition** | Timeline or Parameter Sheet instrument, or Loop Region | `Surface = $region`, `Surface = grass` or `RPM = 1000 to 3000` | The parameter value or range that activates the instrument or loop |
| **Loop** | Instrument | `on` or `off` | Repeats the instrument |
| **File Filter** | Event, sheet, track or instrument | `*_loop` | Limits the row to matching file names. `*` matches any text. |

On a parameter sheet, a numeric position extends to the next start value. A label occupies its own slot. Without a position, the instrument covers the entire sheet.

Distinct wildcard values in a **Position** or **Parameter Condition** can split a playlist into separate instruments. The special `$position` wildcard keeps a layer’s variations together.

## Wildcards

File rows accept REAPER render wildcards such as `$track`, `$parenttrack`, `$region`, `$regionnumber`, `$item` and `$project`. A path can combine text and wildcards, as in `SFX/$parenttrack/$region`.

| Wildcard | Source |
| --- | --- |
| `$region`, `$regionnumber` | Region name and number. Also available in Loop Region and Destination Marker rows. |
| `$marker`, `$markernumber` | Marker name and number for a Destination Marker |
| `$position` | First audible onset in the layer, relative to the event start |
| `$start` | REAPER start time relative to the event’s origin |
| `$tempo` | REAPER tempo and time signature changes for a Tempo Marker |

Loop and marker rows use REAPER’s regions and markers directly. They can map timeline logic even when REAPER renders full-length stems.

`$position` requires WAV files and leading silence intact in REAPER’s render settings. For a group of variations, the first audible onset sets the instrument start. ReaFMOD trims the same duration from each file to preserve timing differences.

## The status of a row

| Status | Meaning |
| --- | --- |
| **New**, **3 new** | Objects to create |
| **In FMOD**, **3 in FMOD** | Existing objects |
| **New: wood** | A label to append to an existing parameter |
| **Named differently** | The files already belong to a track with a different name. Hover for the track name. |
| **Removed in FMOD** | An item deleted in Studio that will stay deleted |
| **Full range** | All instruments cover the whole parameter sheet |
| **0 tracks** in yellow | No matching files |
| Red text | A row error blocks rendering. Details appear at the bottom of the window. |

**Preview** lists each event and track as **New**, **Updated**, **Unchanged** or **Removed in FMOD**. It also shows individual changes, such as `Crossfade: 200 → 500`, and retained edits, such as `Position kept`.

## Presets

[Presets](presets.md) store the rows and REAPER render settings. Track and item selections and the Region Render Matrix remain specific to each project.

<a id="what-happens-when-you-render-again"></a>
## Re-rendering

Save both projects after rendering. The REAPER project stores the rows and the links to the objects in the FMOD Studio project. These links let ReaFMOD find an event even after a rename in Studio.

### Changes in FMOD Studio

| Edit | Next render |
| --- | --- |
| Rename an event or track, or move an event | Updates the linked audio at the current location |
| Rename or move a parameter, bus, bank or audio file | Uses the existing object at its current location |
| Change a setting controlled by a row | Keeps the Studio value |
| Add effects, automation or modulation | Keeps those additions |
| Delete an instrument, marker or sound within an event | Leaves it deleted while the mapping stays the same |
| Delete an entire event | Recreates the event if the rows still specify it |

### Changes in REAPER

| Edit | Next render |
| --- | --- |
| Change the sound | Replaces the audio after the new file is complete |
| Leave the audio unchanged | Skips the file write |
| Move a region, marker or layer | Updates the position unless Studio has an override |
| Include a new region or track in the render | Adds the mapped objects and any new labels |
| Change the name in an Audio Track or instrument row | Renames the object ReaFMOD created |
| Add rows that move sounds to another sheet, track or instrument | Moves the sounds with their settings. ReaFMOD removes its own tracks and instruments left empty by the move. |
| Remove rows | Leaves existing sounds in place |
| Change the path in an Event row | Creates events at the new path and keeps the originals |
| Delete a region or track | Leaves the existing sounds and events in FMOD |

For a matrix render, select the tracks or master mix for each new region in REAPER’s **Region Render Matrix**. A shared audio file updates everywhere it is used.

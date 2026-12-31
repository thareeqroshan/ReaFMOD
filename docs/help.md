# Troubleshooting

[Installation](install.md) · [Rows and wildcards](rows.md) · [Reports](#reports)

## Starting

### ReaFMOD requires ReaImGui

Install **ReaImGui** from ReaPack and restart REAPER.

### FMOD Studio not connected

- Open a project in FMOD Studio on the same computer as REAPER.
- In Studio 2.03.14 or later, enable **Edit → Preferences… → Interface → Enable Script Server** and restart Studio.
- If two versions of Studio are running, close the unused instance.

### Connecting to FMOD Studio…

ReaFMOD waits for Studio to finish loading the project.

### FMOD Studio is busy

Studio may be loading a project, building banks or waiting for a dialog to close.

### FMOD project not saved

Save the project in Studio to establish the asset folder.

### No files to render

Check the source, bounds and file name in **Render settings…**. For a matrix render, assign tracks to regions in REAPER’s **Region Render Matrix**.

## Before rendering

### Unexpected event, track or instrument count

The count at the end of a row reflects the distinct names it generates. For example, `$region` groups regions with the same name. `$regionnumber` separates them.

### No files match these rows

Check for an **Event** row and review the **File Filter** patterns. REAPER has files to render, but the mapping excludes all of them.

### Red outline around a field

The text beside the field identifies the error. The message at the bottom of the window gives details. **Render to FMOD** becomes available once all errors are resolved.

### Wrong folder or an existing event marked New

The folder appears before the event name. A different path creates a new event. Select the existing event from the list and confirm the path in **Preview**.

### Two parameters with the same name

The parameters may be in different folders. A grey folder means the event’s folder has priority. Choose an explicit folder to use a different parameter.

### Duplicate event name

Two events in the same folder have the same name. Rename one in FMOD Studio.

### These files are also used by …

Rendering replaces the shared audio in every event that uses it. A different file name in REAPER’s render settings keeps the new audio separate.

### A numeric parameter cannot have labels

The existing parameter has a numeric range. ReaFMOD preserves its type because other events may depend on it. Use a separate parameter for labels.

### A row accepts one name

The wildcard produces several names where a single value is required. Choose a common value or group the files first, for example with an **Audio Track** set to `$track`.

### Timeline is a reserved name in FMOD

**Volume Automation**, **Parameter Condition** and **Parameter Sheet** require a parameter name. For time-based placement, add a **Timeline** row and set **Position** on the instrument.

### Full range

Without a **Position**, all instruments cover the entire parameter sheet. Set **Position** to a value or a wildcard such as `$region`.

### `$position` works on the Timeline only

On a parameter sheet, **Position** takes a parameter value, label or range. The [engine example](engine.md) uses numeric region names.

### Missing option in the + menu

Each **+** lists the rows allowed under its parent. For example, **Audio Track** belongs under **Timeline** or **Parameter Sheet**. See [the order of rows](rows.md#the-order-of-rows).

### Crossfade requires a numeric range

The sheet needs a numeric parameter and a **Position** for each instrument. Crossfade width uses the same units as the parameter.

### A new label affects a shared parameter

ReaFMOD lists the other events that use the parameter. New labels append to the list. Existing indices stay the same.

### Removed in FMOD

ReaFMOD respects the deletion of a track, instrument or marker in Studio. To restore it, use **Undo** in Studio if available, or restore a saved copy of the project.

### Unchanged after an edit in Studio

Studio edits take precedence. **Unchanged** means the current mapping has no pending changes to apply.

### `$position` requires WAV files

Set the render format to WAV.

### `$position` is unavailable with leading silence trimmed

Disable leading silence trimming in REAPER’s render settings. ReaFMOD measures that silence to place each layer on the timeline.

## Presets

### No files to render after selecting a preset

Presets omit track and item selections and Region Render Matrix assignments. Check the selection or matrix in the current project.

### Save appears without a row edit

A change to REAPER’s render settings also marks the preset as modified. **Save** updates the preset. **Revert to saved** discards the project’s overrides.

### This project only

The preset is missing from the local list. The REAPER project still contains the rows. **Save preset as…** creates a local copy.

### Cannot read the presets file

ReaFMOD leaves an unreadable `ReaFMOD presets.json` intact. Restore a backup in REAPER’s resource folder, or rename the damaged file and save the presets again from the projects.

## Rendering

### The active REAPER project has changed

The active tab changed before rendering started. Return to the original project and click **Render to FMOD** again.

### A different project is open in FMOD Studio

The FMOD project changed during the render. ReaFMOD leaves the newly opened project untouched. Reopen the original project and render again.

### Cannot replace …

The file may be read-only or in use. Check it out in Perforce if needed, stop playback in Studio and render again.

### Cannot write …

The message includes the cause, such as insufficient disk space. ReaFMOD replaces an existing audio file only after the new file is complete.

### Completed with errors

Some changes may already be in FMOD Studio. Review the errors in red, correct them and render again.

### REAPER rendered only … of … files

An empty region or canceled render can leave files missing. FMOD was unchanged.

### Missing parameter label

A condition such as `walk to run` requires both labels in Studio.

### Invalid number or loop setting

The message shows the resolved value. Check the wildcard result. Numeric fields require a number and **Loop** accepts `on` or `off`.

### Kept … changes made in FMOD

An FMOD edit overrides a row setting. **Preview** identifies the retained value. See [Re-rendering](rows.md#re-rendering).

<a id="still-stuck"></a>
## Reports

**Help → Report a problem…** and **Help → Request a feature…** open a draft. Optional details include versions, rows, render settings, file names and the log.

**Preview** lists the selected details. **Continue on GitHub** opens the draft in a browser. GitHub issues are public. Remove confidential names and paths before opening the draft. Check screenshots before attaching them. The issue is published only on submission.

[Open an issue on GitHub](https://github.com/thareeqroshan/ReaFMOD/issues/new)

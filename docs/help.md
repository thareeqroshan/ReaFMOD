# Troubleshooting

[← Tutorials](README.md)

Find the message or problem you see. If it is not listed, [report it](#still-stuck).

## Starting

**ReaFMOD requires ReaImGui**
Install ReaImGui from ReaPack and restart REAPER. See [Install](install.md).

**FMOD Studio not connected**
- Check that a project is open in FMOD Studio, on the same computer.
- FMOD Studio 2.03.14 or newer: turn on **Edit > Preferences… > Interface > Enable Script Server** and restart FMOD Studio.
- If two versions of FMOD Studio are open, close the one you do not need.

**Connecting to FMOD Studio… does not finish**
FMOD Studio is still loading the project. ReaFMOD connects as soon as it is ready.

**FMOD Studio is busy**
FMOD Studio is loading or building, or a dialog is open. Close the dialog in FMOD Studio.

**FMOD project not saved**
A new FMOD project has no folder for audio files until it is saved. Save it once in FMOD Studio.

**No files to render**
Press **Render settings…** and check the source, the bounds and the file name. For the region render matrix, assign tracks to the regions in REAPER's **Region Render Matrix**.

## Before rendering

**The number of events, tracks or instruments is wrong**
Check the number at the end of the row. A wildcard creates one item for every different name. Fewer than expected: several files have the same name. More than expected: the wildcard is different for every file, such as `$regionnumber`.

**No files match these rows**
REAPER has files to render, but no row uses them. Check the text in **File Filter**, and that there is an **Event** row.

**A box has a red frame**
The row has an error. The red text next to it names the error, and the message at the bottom of the window explains it. **Render to FMOD** is available again when all errors are resolved.

**The events go to the wrong folder**
The **Event** row shows the folder in front of the name. Click it and select a folder from your FMOD project. **Preview** shows each event in its folder.

**Preview shows New, but the event is already in FMOD**
The event is in another folder. Click into the box of the **Event** row, type the name, and select it from the list.

**A parameter is in FMOD twice**
The two parameters are in different folders. A grey folder means that no folder is selected; the parameter in the folder of the event is used first. Click the folder in front of the name to select the other one.

**Duplicate event name**
Two events in the same FMOD folder have this name, so ReaFMOD cannot tell them apart. Rename one of them in FMOD Studio.

**These files are also used by …**
Another event uses a file with the same name. Rendering updates the audio there too. To avoid this, change the file name in the render settings.

**… has a numeric range in FMOD and cannot have labels**
The parameter in your FMOD project uses numbers, and the row contains names. Other events may depend on the numbers, so ReaFMOD does not change the parameter. Use another parameter name.

**… accepts one name**
This row requires a single name, but its wildcard results in several. Use a wildcard that is the same for all files of this row, or move the row into a row that splits them, such as an **Audio Track** with `$track`.

**Timeline is a reserved name in FMOD**
**Volume Automation**, **Parameter Condition** and **Parameter Sheet** require a parameter. Click into the box to select one, or type a new name. To start a sound at a time, use a **Timeline** row, and **Position** in its instrument.

**Full range: all sounds on a parameter sheet play together**
Without a **Position**, every sound covers the full range of the sheet. Add a **Position** to the instrument and type `$region` to place each sound separately.

**$position works on the Timeline only**
On a parameter sheet, **Position** is a value of the parameter. Enter a number, or a wildcard that results in a number, such as `$region`.

**An item is not in the + list**
Every **+** lists only what can be added to that row. Instruments are in an **Audio Track**, tracks are in a **Timeline** or a **Parameter Sheet**, and those are in the event. See [the order of rows](rows.md#the-order-of-rows).

**Crossfade requires …**
A crossfade overlaps neighboring sounds, so it requires a parameter with a numeric range, and instruments with a **Position**, such as `$region`.

**Rendering adds a label to …, which is also used by …**
Other events use the same parameter, and the new label is available to them too. Existing labels keep their numbers, so those events do not change.

**A row says Removed in FMOD**
You deleted this track, instrument or marker in FMOD Studio, so ReaFMOD does not add it again. To restore it, use Undo in FMOD Studio, or delete the whole event there and render again.

**Unchanged, although something was changed in FMOD**
ReaFMOD keeps changes made in FMOD, so there is nothing to update.

**$position requires WAV files**
Select WAV as the format in the render settings.

**$position is not available while REAPER's render settings trim leading silence**
Turn this off in the render settings to keep the timing of your layers. ReaFMOD trims the silence itself and has to know its length.

## Presets

**A preset is open, and the window says No files to render**
A preset includes the render settings, but not what is selected in a project. Assign tracks in REAPER's **Region Render Matrix**, or select the tracks or items.

**Save appears, although no row was changed**
REAPER's render settings are part of the preset, and they have changed. Press **Save** to update the preset, or choose **Revert to saved** in the list.

**This project only**
The preset is from another computer, or was deleted from the list. Its rows are complete. **Save preset as…** adds it to your list.

**Cannot read the presets file**
The file `ReaFMOD presets.json` in REAPER's resource folder is damaged. ReaFMOD does not overwrite it, and the rows of your projects are safe. Restore an older version of the file, or rename it and save your presets again.

## Rendering

**The active REAPER project has changed**
Another project tab was selected before the render started. Nothing was changed. Return to the tab you want to render, and press **Render to FMOD** again.

**A different project is open in FMOD Studio**
Another project was opened in FMOD Studio while REAPER was rendering. Nothing was changed in it. Open the right project, and press **Render to FMOD** again.

**Cannot replace …**
Check the file out in Perforce, or stop playback in FMOD Studio, and render again.

**Cannot write …**
The end of the message contains the reason, for example a full disk. ReaFMOD replaces a file only when the new one is complete.

**Completed with errors**
The red messages list what is missing. Everything else is in FMOD. Resolve the errors and render again.

**REAPER rendered only … of … files**
Usually caused by an empty region or a canceled render. FMOD was not changed.

**… has no label "…"**
A condition such as `walk to run` requires both labels in FMOD. Add them there.

**… requires a number**, or **… accepts on or off**
The text in the box results in something else. The message contains the result.

**Kept … changes made in FMOD**
This is not an error. A setting that a row also sets was changed in FMOD, and the change was kept. To use the row again, delete the instrument or event in FMOD and render: a deleted event is created again.

## Still stuck?

Choose **Help > Report a problem…** in the window. Describe what happened and select what to attach: versions, your rows, the render settings, file names, and the log. **Preview** shows exactly what is attached. The report then opens on GitHub in your browser, and nothing is sent until you submit it there. Issues on GitHub are public, so leave out confidential names.

**Help > Request a feature…** works the same way.

A picture of the ReaFMOD window helps. You can paste it into the text on GitHub.

If ReaFMOD does not start, [open an issue](https://github.com/thareeqroshan/ReaFMOD/issues/new) directly.

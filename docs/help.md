# Something is not working

[← Tutorials](README.md)

Find the message or problem you see.

## Starting

**ReaFMOD needs one more thing: ReaImGui**
Install ReaImGui from ReaPack and restart REAPER. See [Install](install.md).

**FMOD Studio is not open**
- Is your project open in FMOD Studio, on the same computer?
- From FMOD Studio 2.03.14 on: turn on **Edit > Preferences… > Interface > Enable Script Server** and restart FMOD Studio.
- Are two versions of FMOD Studio open? Close the one you do not need.

**Connecting to FMOD Studio… stays there**
Your project is still loading in FMOD Studio. ReaFMOD goes on by itself.

**FMOD Studio is busy**
It is loading or building something, or it shows a message that waits for your answer. Look at its window and close the message.

**Connected, but this FMOD project is not saved yet**
A new FMOD project has no folder for audio files until you save it once.

**No files from REAPER**
Press **Render settings…** and check the source, the bounds and the file name. For the region render matrix, the regions need tracks assigned in REAPER's **Region Render Matrix**.

## Before rendering

**The wrong number of events, tracks or instruments**
Look at the number at the end of the row. A wildcard makes one of these for every different name. Less than you expect: some files give the same name. More than you expect: the wildcard is different in every file, such as `$regionnumber`.

**A box has a red frame**
Something is missing in this row. The message at the bottom of the window says what.

**FMOD has no Bank called "…"** (or Output Bus, Tag, and so on)
Press **▾** in the box and choose one from your project. To make a new one, add a row for it with **+ Add**.

**The events go to the wrong place**
Look at **Event Folder** at the top. Press **▾** to choose a folder from your FMOD project. Under **Preview** you see each event in the folder where it will be.

**It says New, but the event is already in FMOD**
It is in another folder. Choose its folder in **Event Folder**.

**Two events have this name**
They are in the same folder in FMOD, so ReaFMOD cannot tell them apart. Rename one of them in FMOD Studio.

**Which one? Type the folder too**
Your FMOD project has several buses or parameters with this name. Type the whole path, for example `SFX/Steps`.

**These files are also used by …**
Another event plays a file with the same name. It will get the new audio as well. If you do not want that, change the file name in the render settings.

**$position needs WAV files**
Choose WAV as the format in the render settings.

**REAPER's render settings trim leading silence**
Turn this off in the render settings when you use `$position`. ReaFMOD cuts the silence itself and needs to know how long it was.

## Rendering

**… cannot be replaced. It is read-only (not checked out?) or FMOD is playing it**
Check the file out in Perforce, or press stop in FMOD Studio. Nothing was changed.

**REAPER did not render … of … files**
Often an empty region, or a render that was stopped. Nothing was changed in FMOD.

**FMOD Studio is busy. Close any open window in FMOD and try again**
A dialog is open in FMOD Studio.

**… has no label "…"**
A condition uses a name that the parameter does not have. Add it to the **Labels** row, or in FMOD.

**… cannot be "…"**
This setting needs a number, or `on` or `off`.

**… would play itself, so it was left out**
An event cannot contain itself in an Event Instrument, also not through another event.

**Kept … changes you made in FMOD**
Not a problem. You changed something that a row also sets, and your change was kept. To use the row again, delete the instrument or event in FMOD, and render: a deleted event is made again.

## Still stuck?

[Open an issue](https://github.com/thareeqroshan/ReaFMOD/issues) and describe what you did. A picture of the ReaFMOD window helps a lot, because it shows your rows and your render settings.

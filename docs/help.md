# Something is not working

[← Tutorials](README.md)

Find the message or problem you see. If it is not here, [report it](#still-stuck).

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

**No file fits these rows**
REAPER has files, but no row uses them. Look at the text in **Only files named**, and check that there is an **Event** row.

**A box has a red frame**
This row cannot work like this. The red words next to it and the message at the bottom of the window say why. **Render to FMOD** waits until it is fixed.

**The events go to the wrong place**
The **Event** row shows the folder in front of the name. Click it and choose a folder from your FMOD project. Under **Preview** you see each event in the folder where it will be.

**It says New, but the event is already in FMOD**
It is in another folder. Click into the box of the **Event** row, type the name, and choose it from the list.

**A parameter is in FMOD twice**
They are in different folders. A folder in grey means that you did not choose one: then the parameter in the folder of the event counts first. Click the folder in front of the name to choose the other one.

**Two events have this name**
They are in the same folder in FMOD, so ReaFMOD cannot tell them apart. Rename one of them in FMOD Studio.

**These files are also used by …**
Another event plays a file with the same name. It will get the new audio as well. If you do not want that, change the file name in the render settings.

**… has the range 0 to 10 in FMOD, so it cannot have labels**
The parameter in your FMOD project works with numbers, and your row gives names. Other events may use its numbers, so ReaFMOD does not change it. Use another name for the parameter.

**… can be only one, and this gives …**
This box needs one value, but its wildcard gives several. Use a wildcard that is the same for all files of this row, or move the row into a row that splits them, such as an **Audio Track** with `$track`.

**… needs a parameter, and Timeline is not one**
**Volume Automation**, **Parameter Condition** and **Parameter Sheet** follow a parameter. Click into the box to choose one, or type a new name. To start a sound at a time, use a **Timeline** row, and **Position** in its instrument.

**All sounds on a parameter sheet play together**
No row says where they go, so every sound covers the whole sheet. Add a **Position** to the instrument and type `$region`, and each one gets its own place.

**$position is a time, for the Timeline**
On a parameter sheet, **Position** is a value of the parameter. Type a number, or a wildcard that gives one, such as `$region`.

**What I want to add is not behind the +**
Every **+** offers what comes next in that row. Instruments are in an **Audio Track**, tracks are in a **Timeline** or a **Parameter Sheet**, and those are in the event. See [the order of rows](rows.md#the-order-of-rows).

**Crossfade needs …**
A crossfade goes from one sound to the next, so it needs a parameter with a range, and instruments with a **Position**, such as `$region`.

**It is also used by …**
Other events use the same parameter. They get the new labels too. That changes nothing for them: labels that were there keep their place.

**A row says removed**
You deleted this track, instrument or marker in FMOD Studio, so ReaFMOD does not make it again. To get it back, use Undo in FMOD Studio, or delete the whole event there and render again.

**No change, but I changed something in FMOD**
That is fine. ReaFMOD keeps what you changed there.

**$position needs WAV files**
Choose WAV as the format in the render settings.

**REAPER's render settings trim leading silence**
Turn this off in the render settings to keep the timing of your layers. ReaFMOD cuts the silence itself and needs to know how long it was.

## Presets

**I chose a preset, and it says No files from REAPER**
A preset brings the render settings, but it cannot know what to render in this project. Set the regions in REAPER's **Region Render Matrix**, or select the tracks or items.

**Save is next to the preset, but I did not change a row**
REAPER's render settings are part of the preset, and they are different now. Press **Save** to put them into the preset, or choose **Go back to the saved preset** in the list.

**A preset is only in this project**
It is from another computer, or somebody deleted it from the list. Its rows are all there. **Save as new preset…** puts it into your list.

**Your presets cannot be read**
The file `ReaFMOD presets.json` in REAPER's resource folder is damaged. ReaFMOD does not write over it, and the rows of your projects are safe. Bring back an older version of the file, or rename it and save your presets again.

## Rendering

**Another project is in front in REAPER now**
You went to another project tab before the render started. Nothing was changed. Go back to the tab you want to render, and press **Render to FMOD** again.

**Another project is open in FMOD Studio now**
Somebody opened another project in FMOD Studio while REAPER was rendering. Nothing was changed. Open the right one, and press **Render to FMOD** again.

**… cannot be replaced. It is read-only (not checked out?) or FMOD is playing it**
Check the file out in Perforce, or press stop in FMOD Studio. Nothing was changed.

**Could not write …**
The end of the message says why, for example that the disk is full. Nothing was changed: ReaFMOD replaces a file only when the new one is complete.

**Not everything worked**
The red sentences above it say what is missing. Everything else is in FMOD. Fix the problem and render again.

**REAPER did not render … of … files**
Often an empty region, or a render that was stopped. Nothing was changed in FMOD.

**FMOD Studio is busy. Close any open window in FMOD and try again**
A dialog is open in FMOD Studio.

**… has no label "…"**
A condition such as `walk to run` needs both labels in FMOD. Add them there.

**… needs a number**, or **… can be on or off**
The text in the box gives something else. The message says what.

**Kept … changes you made in FMOD**
Not a problem. You changed something that a row also sets, and your change was kept. To use the row again, delete the instrument or event in FMOD, and render: a deleted event is made again.

## Still stuck?

Choose **Help > Report a problem…** in the window. You write what happened and choose what to add: versions, your rows, the render settings, file names, and the log of what ReaFMOD did. You see the whole text before it goes anywhere. Then your browser opens GitHub with it, and nothing is sent until you submit it there. Everybody can read it on GitHub, so leave out names that are secret.

**Help > Ask for a feature…** works the same way.

A picture of the ReaFMOD window helps a lot. You can paste it into the text on GitHub.

If ReaFMOD does not start, [open an issue](https://github.com/thareeqroshan/ReaFMOD/issues/new) yourself.

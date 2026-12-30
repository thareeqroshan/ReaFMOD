# 7. Presets for your next project

[← Tutorials](README.md) · Look things up: [Rows and wildcards](rows.md)

You save the footsteps and the music as presets, and use them again in a project of your own.

**Sessions:** `examples/Footsteps/Footsteps.RPP` and `examples/Music/Music.RPP`

A preset is your rows together with REAPER's render settings: the source, the bounds, the file name and the format. Choosing one switches all of it, so you only have to press **Render to FMOD**.

## Steps

1. Open the footsteps session with the rows from [tutorial 3](surfaces.md). At the top of ReaFMOD, click the box next to **Preset**. It says **No preset**. Choose **Save as new preset…**, type `Footsteps`, and press **Save**.

2. Open the music session with the rows from [tutorial 4](music.md), and save them as `Music` in the same way.

   The list has both presets now. It is the same list in every REAPER project on your computer.

3. Open a project of your own, click the box next to **Preset**, and choose `Footsteps`. The rows are there, and REAPER's render settings are the ones from the footsteps session.

   What is different in every project is still your choice: the regions in REAPER's **Region Render Matrix**, or the tracks and items that are selected. Then press **Render to FMOD**.

4. In the **Event** row, click the folder `Player` in front of the name, type `Enemy` and press Enter. The button **Save** appears, because the rows are no longer the same as in the preset.

   You do not have to press it. This project remembers your change, also when you choose `Music` and come back. The list says **changed in this project**.

   ![The list of presets. Footsteps was changed in this project](images/tutorials/presets-1.png)

5. Press **Save** only if you want the change in the preset itself, for your other projects. To undo it, choose **Go back to the saved preset** in the list.

## Good to know

- A change in REAPER's render settings counts too. If you choose another source, **Save** appears.
- Your other projects do not change by themselves. A project that uses a preset keeps its rows until you choose the preset there again.
- **No preset** in the list has the rows that you did not save as a preset. You can go back to them at any time.
- To change a preset completely, save other rows with the same name. The button says **Replace** then.
- **×** in the list deletes a preset. Nothing changes in FMOD.
- The rows are saved in the REAPER project too. If somebody else opens it, they have the same setup, also without your presets.
- The presets are in the file `ReaFMOD presets.json` in REAPER's resource folder (**Options > Show REAPER resource path**).

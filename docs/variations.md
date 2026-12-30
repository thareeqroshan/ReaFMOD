# 1. Footsteps with variations

[← Tutorials](README.md) · Next: [A jump in layers](layers.md)

You turn twelve footsteps into three events, each with four variations.

**Session:** `examples/Footsteps/Footsteps.RPP`, from the [example sessions](README.md#get-the-example-sessions)

![A REAPER track with short regions called grass, stone and wood](images/tutorials/footsteps-session.png)

There is one region per footstep. The regions are called `grass`, `stone` and `wood`, four of each. The render settings are ready: every region becomes one file.

## Steps

1. Open an FMOD project and the session, and run **ReaFMOD**.

   There is one row, `Event`, with the same name as your files. So right now you would get one event per file: 12 files, 12 events.

   ![ReaFMOD with one Event row and twelve events](images/tutorials/variations-1.png)

2. Change the box of the **Event** row to `Footsteps/$region`. `Footsteps` is a folder in FMOD's Events browser, and `$region` is what your events are called.

   When you type the `/`, the folder goes in front of the name, next to the folder icon. ReaFMOD makes it if your project does not have it. To choose a folder you already have, click the icon.

   `$region` is REAPER's wildcard for the region name. Type `$` and the list shows all wildcards, each with its result for your files.

   Four files are now called `grass`, so they share one event. Several sounds in the same place become a **Multi Instrument**.

   ![Three events called grass, stone and wood, each with a Multi Instrument of four sounds](images/tutorials/variations-2.png)

3. Look at **Preview**. It shows the result before you render. Everything is **New**, because nothing of it is in FMOD yet. Press **Render to FMOD**.

4. Look at the result in FMOD Studio, press play a few times, and save the project there.

   ![The event grass in FMOD Studio, with four sounds in its playlist](images/tutorials/variations-3.png)

## Your rows

```text
Event                       Footsteps/$region
```

## Good to know

- **A wildcard splits, the same name joins.** That is all there is to it. The name `Footsteps/all` in the **Event** row would put all twelve files into one event.
- `$region/$regionnumber` would make a folder per surface with one event per file.
- The audio files go into a folder with the same name, inside FMOD's **Assets**.
- ReaFMOD never deletes events. If you render the 12 single events first and then change the row, the first 12 stay in FMOD until you delete them there.

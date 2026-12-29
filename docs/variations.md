# 1. Footsteps with variations

[← Tutorials](README.md) · Next: [A jump in layers](layers.md)

You turn twelve footsteps into three events, each with four variations.

**Session:** `examples/Footsteps/Footsteps.RPP`

![A REAPER track with short regions called grass, stone and wood](images/tutorials/footsteps-session.png)

There is one region per footstep. The regions are called `grass`, `stone` and `wood`, four of each. The render settings are ready: every region becomes one file.

## Steps

1. Open an FMOD project and the session, and run **ReaFMOD**.

   There is one row, `Event`, with the same name as your files. So right now you would get one event per file: 12 files, 12 events.

   ![ReaFMOD with one Event row and twelve events](images/tutorials/variations-1.png)

2. Type `Footsteps` into the box of **Event Folder**. This is where your events go: a folder in FMOD's Events browser.

   ReaFMOD makes the folder if your project does not have it. While you type, a list shows the folders you already have. Press Enter or click to choose one.

3. Change the box of the **Event** row to `$region`. This is what your events are called.

   `$region` is REAPER's wildcard for the region name. Type `$` and the list shows all wildcards, each with what it gives for your files.

   Four files are now called `grass`, so they share one event. Several sounds in the same place become a **Multi Instrument**.

   ![Three events called grass, stone and wood, each with a Multi Instrument of four sounds](images/tutorials/variations-2.png)

4. Look at **Preview**. It shows what you will get. Everything says **New**, because nothing of it is in FMOD yet. Press **Render to FMOD**.

5. Look at the result in FMOD Studio, press play a few times, and save the project there.

   ![The event grass in FMOD Studio, with four sounds in its playlist](images/tutorials/variations-3.png)

## Your rows

```text
Event Folder                Footsteps
Event                       $region
```

## Good to know

- **A wildcard splits, the same name joins.** That is all there is to it. The name `all` in the **Event** row would put all twelve files into one event.
- `$region/$regionnumber` would make a folder per surface with one event per file.
- ReaFMOD never deletes events. If you render the 12 single events first and then change the row, the first 12 stay in FMOD until you delete them there.

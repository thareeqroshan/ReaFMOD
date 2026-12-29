# 5. A car engine

[← Tutorials](README.md) · Next: [Buses, banks and random pitch](mixer.md)

You put four engine loops on a parameter called `RPM`, and let the pitch follow it.

**Session:** `examples/Engine/Engine.RPP`

![One track with four regions called 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

Four loops. Each region is called after the RPM of its loop. This name does all the work.

## Steps

1. Run **ReaFMOD**, type `Vehicles` into **Event Folder**, and change the **Event** row to `Engine`.

2. Press **+ Add**, search for **Single Instrument**, and change its box to `$region`. This gives one instrument per loop.

3. With the small **+** in the **Single Instrument** row, add **Parameter Sheet** and type `RPM = $region`. The instruments now sit on `RPM` and not on the timeline, each one at the number in its name. It goes on until the next one starts.

   If your project has no parameter called `RPM`, ReaFMOD makes it, with the range the loops need.

4. Press the same **+** again and choose **Crossfade**. With `500`, every loop goes on for 500 RPM into the next one, while they fade into each other.

   ![The preview shows a sheet called RPM with four instruments that cross into each other](images/tutorials/engine-1.png)

5. With the same **+**, add **Loop** `on` and **Autopitch**. Then press the small **+** in the **Autopitch** row and add **Root Pitch** `$region`.

   Root Pitch is the RPM at which a loop sounds as you recorded it. Above that, the pitch rises.

   ![All rows of the engine](images/tutorials/engine-2.png)

6. Press **Render to FMOD**. In FMOD Studio, press play and turn `RPM`. Autopitch is in the instrument's **Automation & Modulation**.

   ![The engine in FMOD Studio on its RPM sheet](images/tutorials/engine-3.png)

## Your rows

```text
Event Folder                Vehicles
Event                       Engine
  Single Instrument         $region
    Parameter Sheet         RPM = $region
    Crossfade               500
    Loop                    on
    Autopitch               Pitch
      Root Pitch            $region
```

## Good to know

- Any box can use a wildcard, also boxes that need a number. Name things in REAPER after the number, and one row sets them all.
- For another range, add a **Parameter** row called `RPM` with **Minimum** and **Maximum**. A parameter that is in FMOD already only gets wider, never smaller.
- Another loop needs one thing: a region with its number in REAPER. The loop before it makes room.
- Labels work the same way: `Surface = $track` gives every track the space of its label.
- To say both ends yourself, call a region `1000 to 3500`, or add **Position** and **Length** rows. They decide over the name.
- Change a place or a fade in FMOD, and yours stays when you render again.

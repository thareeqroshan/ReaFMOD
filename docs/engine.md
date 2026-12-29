# 5. A car engine

[← Tutorials](README.md) · Next: [Buses, banks and random pitch](mixer.md)

You put four engine loops on a parameter called `RPM`, and let the pitch follow it.

**Session:** `examples/Engine/Engine.RPP`

![One track with four regions called 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

Four loops. Each region is called after the RPM of its loop. This name does all the work.

## Steps

1. Run **ReaFMOD**, type `Vehicles` into **Event Folder**, and change the **Event** row to `Engine`.

2. Press **+ Add**, search for **Single Instrument**, and change its box to `$region`. This gives one instrument per loop.

3. With the small **+** in the **Single Instrument** row, add:
   - **Parameter Sheet** `RPM`: the instruments sit on RPM and not on the timeline. If your project has no parameter with this name, ReaFMOD makes it.
   - **Position** `$region`: every loop starts at its own RPM.
   - **Length** `2000`: and covers the next 2000.

   The first loop starts at 1000 and the last one ends at 9000, so that is the range of `RPM`.

   ![The preview shows a sheet called RPM with four instruments next to each other](images/tutorials/engine-1.png)

4. With the same **+**, add **Loop** `on` and **Autopitch**. Then press the small **+** in the **Autopitch** row and add **Root Pitch** `$region`.

   Root Pitch is the RPM at which a loop sounds as you recorded it. Above that, the pitch rises.

   ![All rows of the engine](images/tutorials/engine-2.png)

5. Press **Render to FMOD**. In FMOD Studio, press play and turn `RPM`. Autopitch is in the instrument's **Automation & Modulation**.

   ![The engine in FMOD Studio on its RPM sheet](images/tutorials/engine-3.png)

6. For smooth changes between the loops, drag their edges over each other in FMOD, so they crossfade. Your crossfades stay when you render again.

## Your rows

```text
Event Folder                Vehicles
Event                       Engine
  Single Instrument         $region
    Parameter Sheet         RPM
    Position                $region
    Length                  2000
    Loop                    on
    Autopitch               Pitch
      Root Pitch            $region
```

## Good to know

- Any box can use a wildcard, also boxes that need a number. Name things in REAPER after the number, and one row sets them all.
- For another range, add a **Parameter** row called `RPM` with **Minimum** and **Maximum**. A parameter that is in FMOD already only gets wider, never smaller.
- Without **Length**, an instrument on a parameter sheet goes on to the end of the range.

# 5. A car engine

[← Tutorials](README.md) · Next: [Buses, banks and random pitch](mixer.md)

You put four engine loops on a parameter called `RPM`, and let the pitch follow it.

**Session:** `examples/Engine/Engine.RPP`

![One track with four regions called 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

Four loops. Each region is called after the RPM of its loop. This name does all the work.

## Steps

1. Run **ReaFMOD**, type `Vehicles` into **Event Folder**, and change the **Event** row to `Engine`.

2. Press **+ Add**, choose **Parameter**, and name it `RPM`. With the small **+** in this row, add **Minimum** `1000` and **Maximum** `9000`.

3. Press **+ Add**, search for **Single Instrument**, and change its box to `$region`. This gives one instrument per loop.

4. With the small **+** in the **Single Instrument** row, add:
   - **Parameter Sheet** `RPM`: the instruments sit on RPM and not on the timeline.
   - **Position** `$region`: every loop starts at its own RPM.
   - **Length** `2000`: and covers the next 2000.

   ![The preview shows a sheet called RPM with four instruments next to each other](images/tutorials/engine-1.png)

5. With the same **+**, add **Loop** `on` and **Autopitch**. Then press the small **+** in the **Autopitch** row and add **Root Pitch** `$region`.

   Root Pitch is the RPM at which a loop sounds as you recorded it. Above that, the pitch rises.

   ![All rows of the engine](images/tutorials/engine-2.png)

6. Press **Render to FMOD**. In FMOD Studio, press play and turn `RPM`. Autopitch is in the instrument's **Automation & Modulation**.

   ![The engine in FMOD Studio on its RPM sheet](images/tutorials/engine-3.png)

7. For smooth changes between the loops, drag their edges over each other in FMOD, so they crossfade. Your crossfades stay when you render again.

## Your rows

```text
Event Folder                Vehicles
Event                       Engine
  Parameter                 RPM
    Minimum                 1000
    Maximum                 9000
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
- Without **Length**, an instrument on a parameter sheet goes on to the end of the range.

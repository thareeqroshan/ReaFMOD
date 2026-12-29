# 5. A car engine

[← Tutorials](README.md) · Next: [A bus and a bank for your event](mixer.md)

You put four engine loops on a parameter called `RPM`, and let them fade into each other.

**Session:** `examples/Engine/Engine.RPP`

![One track with four regions called 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

Four loops. Each region is called after the RPM of its loop. This name does all the work.

## Steps

1. Run **ReaFMOD**, type `Vehicles` into **Event Folder**, and change the **Event** row to `Engine`.

2. Press **+ Add**, choose **Single Instrument**, and change its box to `$region`. This gives one instrument per loop.

3. With the small **+** in the **Single Instrument** row, add **Parameter Sheet** and type `RPM = $region`. The instruments now sit on `RPM` and not on the timeline, each one at the number in its name. It goes on until the next one starts.

   If your project has no parameter called `RPM`, ReaFMOD makes it, with the range the loops need.

4. Press the same **+** again and choose **Crossfade**. With `500`, every loop goes on for 500 RPM into the next one, while they fade into each other.

   ![The preview shows a sheet called RPM with four instruments that cross into each other](images/tutorials/engine-1.png)

5. With the same **+**, add **Loop**. Its box says `on`, so the sounds play until the event stops.

   ![All rows of the engine](images/tutorials/engine-2.png)

6. Press **Render to FMOD**. In FMOD Studio, press play and turn `RPM`.

   ![The engine in FMOD Studio on its RPM sheet](images/tutorials/engine-3.png)

## Your rows

```text
Event Folder                Vehicles
Event                       Engine
  Single Instrument         $region
    Parameter Sheet         RPM = $region
    Crossfade               500
    Loop                    on
```

## Good to know

- The pitch does not follow `RPM` yet. Add **Autopitch** to the instruments in FMOD Studio once. It stays there when you render again.
- You can change the range of `RPM` in FMOD. ReaFMOD makes it wider when a new loop needs that, and never smaller.
- Another loop needs one thing: a region with its number in REAPER. The loop before it makes room.
- Labels work the same way: `Surface = $track` gives every track the space of its label.
- To say both ends yourself, call a region `1000 to 3500`.
- Change a place or a fade in FMOD, and yours stays when you render again.

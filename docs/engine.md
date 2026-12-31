# 5. A car engine

[← Tutorials](README.md) · Next: [A bus and a bank for your event](mixer.md)

You put four engine loops on a parameter called `RPM`, and let them fade into each other.

**Session:** `examples/Engine/Engine.RPP`, from the [example sessions](README.md#get-the-example-sessions)

![One track with four regions called 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

Four loops. Each region is called after the RPM of its loop. This name does all the work.

## Steps

1. Run **ReaFMOD** and change the **Event** row to `Vehicles/Engine`.

2. Press **+ Add**, choose **Parameter Sheet**, and type `RPM`. If your project has no parameter called `RPM`, ReaFMOD makes it, with the range the loops need. It goes into the same folder as the event: `Vehicles`, in grey in front of the name.

3. With the small **+** in the **Parameter Sheet** row, add an **Audio Track** and type `Loops`. With the small **+** in the **Audio Track** row, add a **Single Instrument**. This creates one instrument per loop.

4. The instrument comes with a **Position**: its place on the sheet, so a value of `RPM`. Type `$region`. Every loop now starts at the number in its name, and goes on until the next one starts.

5. With the **+** in the **Parameter Sheet** row, add a **Crossfade**, and type `500`. Every loop goes on for 500 RPM into the next one, while they fade into each other.

   ![The preview shows a sheet called RPM with four instruments that cross into each other](images/tutorials/engine-1.png)

6. With the **+** in the **Single Instrument** row, add **Loop**. Its box says `on`, so the sounds play until the event stops.

   ![All rows of the engine](images/tutorials/engine-2.png)

7. Press **Render to FMOD**. In FMOD Studio, press play and turn `RPM`.

   ![The engine in FMOD Studio on its RPM sheet](images/tutorials/engine-3.png)

## Your rows

```text
Event                       Vehicles/Engine
  Parameter Sheet           RPM
    Audio Track             Loops
      Single Instrument
        Position            $region
        Loop                on
    Crossfade               500
```

## Good to know

- The pitch does not follow `RPM` yet. Add **Autopitch** to the instruments in FMOD Studio once. It stays there when you render again.
- You can change the range of `RPM` in FMOD. ReaFMOD makes it wider when a new loop needs that, and never smaller.
- Another loop needs one thing: a region with its number in REAPER. The loop before it makes room.
- Labels work the same way: on a sheet called `Surface`, a **Position** of `$track` gives every track the space of its label.
- To say both ends yourself, call a region `1000 to 3500`.
- Change a place or a fade in FMOD, and yours stays when you render again.

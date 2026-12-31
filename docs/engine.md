# 5. Engine loops

[← Tutorials](README.md) · [Routing →](mixer.md)

Four engine loops on an `RPM` parameter sheet, with a 500 RPM crossfade between adjacent loops.

**Session** · `examples/Engine/Engine.RPP` · [Example sessions](README.md#get-the-example-sessions)

![One REAPER track with regions named 1000, 3000, 5000 and 7000](images/tutorials/engine-session.png)

The region name gives the starting RPM of each loop.

## Rows

```text
Event                       Vehicles/Engine
  Parameter Sheet           RPM
    Audio Track             Loops
      Single Instrument
        Position            $region
        Loop                on
    Crossfade               500
```

## Setup

1. Set **Event** to `Vehicles/Engine`.
2. Choose **+ Add → Parameter Sheet** and enter `RPM`. A new parameter defaults to the `Vehicles` folder. ReaFMOD derives its range from the loop positions.
3. Under **Parameter Sheet**, add **Audio Track** named `Loops`. Under that track, add **Single Instrument**.
4. Set the instrument’s **Position** to `$region`. Each loop starts at its named RPM and extends to the next position.
5. Under **Parameter Sheet**, add **Crossfade** with a value of `500`. The first loop now extends to 3500 RPM, overlapping the second from 3000 to 3500 RPM.

   ![Four overlapping instruments on the RPM sheet](images/tutorials/engine-1.png)

6. Under **Single Instrument**, add **Loop** and keep `on`.

   ![The completed engine mapping with looping enabled](images/tutorials/engine-2.png)

7. Click **Render to FMOD**. In FMOD Studio, start playback and vary `RPM`.

   ![The Engine event on its RPM sheet in FMOD Studio](images/tutorials/engine-3.png)

## Range and pitch

- The example produces a range of 1000–9000 RPM. To add a loop, name its region after the starting RPM and enable **Master mix** for that region in REAPER’s **Region Render Matrix**. ReaFMOD extends the range if necessary and never shortens it.
- A region named `1000 to 3500` sets both endpoints explicitly.
- On a labeled sheet such as `Surface`, a **Position** of `$track` places each recording on its matching label.
- **Autopitch** in FMOD Studio controls pitch. Re-rendering preserves it, along with positions and fades edited in Studio.

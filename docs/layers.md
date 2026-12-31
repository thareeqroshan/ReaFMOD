# 2. Layered jumps

[← Tutorials](README.md) · [Footstep surfaces →](surfaces.md)

One jump event with three layers. Each layer has three variations.

**Session** · `examples/Jump/Jump.RPP` · [Example sessions](README.md#get-the-example-sessions)

![Three jump regions across the whoosh, cloth and land tracks](images/tutorials/jump-session.png)

The Region Render Matrix renders each track in each region. All nine files share the region name `jump`.

## Rows

```text
Event                       Player/$region
  Timeline
    Audio Track             $track
```

## Setup

1. Set **Event** to `Player/$region`. With only this row, all nine files share one Multi Instrument. Each playback would select just one file.

   ![One Multi Instrument containing all nine files](images/tutorials/layers-1.png)

2. Choose **+ Add → Timeline**.

   ![Timeline in the Add menu](images/tutorials/layers-add.png)

3. In the **Timeline** row, choose **+ → Audio Track**. Keep the default `$track`. Each REAPER track now has its own Multi Instrument.

   ![Preview of three layers at different start times](images/tutorials/layers-2.png)

4. Click **Render to FMOD**. In FMOD Studio, audition `Player/jump`. Save both projects so REAPER retains the link to the event.

   ![The jump event in FMOD Studio](images/tutorials/layers-4.png)

The whoosh starts at 0 ms, the cloth at 50 ms and the landing at 520 ms. FMOD picks one variation per layer.

## Re-rendering

1. In FMOD Studio, rename `jump` to `hero_jump`, set `whoosh` to −6 dB and move the `land` instrument to 600 ms.
2. In REAPER, move the first cloth take from 50 ms to 80 ms and lower its level.
3. Check **Preview** and click **Render to FMOD** again.

The cloth layer now starts at 62 ms, the earliest of the three takes. The event is still named `hero_jump`, the whoosh is still at −6 dB and the landing stays at 600 ms. **Position kept** marks the timing override. Save both projects.

![ReaFMOD reports an updated event and a retained FMOD edit](images/tutorials/again-1.png)

## Timing

ReaFMOD reads the first audible sample in each WAV file. It trims the silence common to the variations of a layer and preserves the timing differences between takes.

A numeric **Position** sets the instrument start and preserves each file’s leading silence. At `0`, the instrument starts at the beginning of the event, including any silence in the WAV. See [position wildcards](rows.md#wildcards).

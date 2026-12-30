# 2. A jump in layers

[← Tutorials](README.md) · Next: [One footstep event for every surface](surfaces.md)

You render three variations of a jump as separate layers. In FMOD, every layer gets its own track and starts exactly where it starts in REAPER. After that, you change something and render again.

**Session:** `examples/Jump/Jump.RPP`, from the [example sessions](README.md#get-the-example-sessions)

![Three tracks, whoosh, cloth and land, with three regions called jump](images/tutorials/jump-session.png)

Three tracks, and three regions called `jump`. The region render matrix renders every track of every region, so this gives 9 files.

## Steps

1. Run **ReaFMOD** and change the **Event** row to `Player/$region`.

   All nine files have the region name `jump`, so they are in one event. But they are all in one Multi Instrument, and FMOD would play only one of the nine.

   ![One event with one Multi Instrument of nine sounds](images/tutorials/layers-1.png)

2. Press **+ Add** and choose **Timeline**. An event in FMOD has sheets: the Timeline, parameter sheets and an Action Sheet. Everything else goes on one of them.

   ![The list behind + Add, with a search box on top](images/tutorials/layers-add.png)

3. Press the small **+** at the right end of the **Timeline** row and choose **Audio Track**. Its box says `$track`: one audio track in FMOD for each track in REAPER. The big **+ Add** adds to the event. The small **+** in a row adds to that row.

   Every layer starts where its sound starts inside the region. Cloth and land come a little later, as in REAPER.

   ![The event has the tracks whoosh, cloth and land at their own times](images/tutorials/layers-2.png)

4. Press **Render to FMOD** and look at the event in FMOD Studio.

   ![The event jump in FMOD Studio with three tracks at different times](images/tutorials/layers-4.png)

   FMOD picks a random whoosh, cloth and landing each time, and the timing of the jump stays right.

## Your rows

```text
Event                       Player/$region
  Timeline
    Audio Track             $track
```

## Change something and render again

This is where it saves you the most time.

1. In **FMOD**, rename the event `jump` to `hero_jump`, turn the track `whoosh` down, and drag the instrument on the track `land` a little to the right.
2. In **REAPER**, change something about the cloth.
3. Press **Render to FMOD** again.

![The status line says that one event was updated and one change from FMOD was kept](images/tutorials/again-1.png)

The new cloth is in the event. Your name, your volume and your new place for `land` are still there. **Preview** says so before you render, too: `keeps your Position`. ReaFMOD only changes what it made and what you did not touch since.

## Good to know

- To find where a sound starts, ReaFMOD listens for the first sound in each file, so this needs WAV files. The silence before it is cut, and small timing differences between the variations stay as they are in REAPER.
- For another start, put an instrument in the **Audio Track** row, and a **Position** in the instrument: `0` puts everything at the start, and `$start` uses the time in the whole project.

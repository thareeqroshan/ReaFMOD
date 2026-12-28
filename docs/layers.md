# 2. A jump in layers

[← Tutorials](README.md) · Next: [One footstep event for every surface](surfaces.md)

You render three variations of a jump as separate layers. In FMOD, every layer gets its own track and starts exactly where it starts in REAPER. After that, you change something and render again.

**Session:** `examples/Jump/Jump.RPP`

![Three tracks, whoosh, cloth and land, with three regions called jump](images/tutorials/jump-session.png)

Three tracks, and three regions called `jump`. The region render matrix renders every track of every region, so this gives 9 files.

## Steps

1. Run **ReaFMOD**. Type `Player` into **Event Folder**, and change the **Event** row to `$region`.

   All nine files have the region name `jump`, so they are in one event. But they are all in one Multi Instrument, and FMOD would play only one of the nine.

   ![One event with one Multi Instrument of nine sounds](images/tutorials/layers-1.png)

2. Press **+ Add** and choose **Audio Track**. Its box says `$track`: one audio track in FMOD for each track in REAPER.

   ![The list behind + Add, with a search box and the most used things below it](images/tutorials/layers-add.png)

   ![The event now has the tracks whoosh, cloth and land](images/tutorials/layers-2.png)

3. The layers still start together. Press **+ Add** again and choose **Position**. Its box says `$position`: every instrument starts where its sound starts inside the region.

   ![Cloth and land now start later](images/tutorials/layers-3.png)

4. Press **Render to FMOD** and look at the event in FMOD Studio.

   ![The event jump in FMOD Studio with three tracks at different times](images/tutorials/layers-4.png)

   FMOD picks a random whoosh, cloth and landing each time, and the timing of the jump stays right.

## Your rows

```text
Event Folder                Player
Event                       $region
  Audio Track               $track
  Position                  $position
```

## Change something and render again

This is where it saves you the most time.

1. In **FMOD**, rename the event `jump` to `hero_jump`, turn the track `whoosh` down, and drag the instrument on the track `land` a little to the right.
2. In **REAPER**, change something about the cloth.
3. Press **Render to FMOD** again.

![The status line says that one event was updated and one change from FMOD was kept](images/tutorials/again-1.png)

The new cloth is in the event. Your name, your volume and your new place for `land` are still there. ReaFMOD only changes what it made and what you did not touch since.

## Good to know

- `$position` listens for the first sound in each file, so it needs WAV files. The silence before it is cut, and small timing differences between the variations stay as they are in REAPER.
- To put files at their time in the whole project instead of inside their region, use `$start`.

# 3. One footstep event for every surface

[← Tutorials](README.md) · Next: [Music that follows the game](music.md)

You make one event that plays the right footstep for the surface the game reports.

**Session:** `examples/Footsteps/Footsteps.RPP`, the same as in tutorial 1

## Steps

1. Run **ReaFMOD** and type `Player` into **Event Folder**, and change the **Event** row to `Footsteps`. There is no wildcard in it, so all twelve files go into this one event.

2. Press **+ Add**, choose **Parameter**, and name it `Surface`.

3. Press the small **+** at the right end of the **Parameter** row and choose **Labels**. Type `grass, stone, wood`.

   The big **+ Add** adds to the event. The small **+** in a row adds to that row.

   ![The Event row with a Parameter row and a Labels row inside it](images/tutorials/surfaces-1.png)

4. Press **+ Add**, choose **Audio Track**, and change its box to `$region`. Now every surface has its own track.

5. Press the small **+** in the **Audio Track** row and choose **Multi Instrument**. Change its box to `$region`.

6. Press the small **+** in the **Multi Instrument** row and choose **Parameter Condition**. Type `Surface = $region`.

   Every instrument now plays only when `Surface` has its own name.

   ![Three tracks, each with a Multi Instrument of four sounds](images/tutorials/surfaces-2.png)

7. Press **Render to FMOD**. In FMOD Studio, change `Surface` and press play.

   Select an instrument and open **Trigger Behavior** to see its condition.

   ![The event in FMOD Studio with a track for each surface and the parameter Surface](images/tutorials/surfaces-3.png)

## Your rows

```text
Event Folder                Player
Event                       Footsteps
  Parameter                 Surface
    Labels                  grass, stone, wood
  Audio Track               $region
    Multi Instrument        $region
      Parameter Condition   Surface = $region
```

## Good to know

- A new surface needs two things: regions with its name in REAPER, and its name in **Labels**.
- Your game can use the number of a label: `grass` is 0, `stone` is 1. These numbers stay the same. ReaFMOD puts new labels at the end, and never moves or removes one.
- Conditions also take numbers: `Speed = 3`, or a range: `Speed = 3 to 5`.
- If the parameter is already in your FMOD project, press **▾** in the box and choose it. ReaFMOD uses the one you have.

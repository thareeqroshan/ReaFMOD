# 3. One footstep event for every surface

[← Tutorials](README.md) · Next: [Music that follows the game](music.md)

You make one event that plays the right footstep for the surface the game reports.

**Session:** `examples/Footsteps/Footsteps.RPP`, the same as in tutorial 1, from the [example sessions](README.md#get-the-example-sessions)

## Steps

1. Run **ReaFMOD** and change the **Event** row to `Player/Footsteps`. There is no wildcard in it, so all twelve files go into this one event.

2. Press **+ Add** and choose **Timeline**. With the small **+** in the **Timeline** row, add an **Audio Track**, and change its box to `$region`. Now every surface has its own track.

   ![Three tracks called grass, stone and wood](images/tutorials/surfaces-1.png)

3. With the small **+** in the **Audio Track** row, add a **Multi Instrument**. It needs no name.

4. With the small **+** in the **Multi Instrument** row, add a **Parameter Condition**, and type `Surface = $region`. `Surface` is the name of the parameter. If your project does not have it, ReaFMOD makes it in the folder of your event, which you see in grey in front of the name. Click it for another folder.

   ![The list under the box shows grass, stone and wood as the results of $region](images/tutorials/surfaces-list.png)

   Every instrument now plays only when `Surface` has its name. The names of the regions become the labels of the parameter, so there is no list to type.

   ![Each instrument with its condition, and the labels of Surface in blue because they are new](images/tutorials/surfaces-2.png)

5. Press **Render to FMOD**. In FMOD Studio, change `Surface` and press play.

   Select an instrument and open **Trigger Behavior** to see its condition.

   ![The event in FMOD Studio with a track for each surface and the parameter Surface](images/tutorials/surfaces-3.png)

## Your rows

```text
Event                       Player/Footsteps
  Timeline
    Audio Track             $region
      Multi Instrument
        Parameter Condition Surface = $region
```

## Good to know

- A new surface needs one thing: regions with its name in REAPER. The row shows `New: snow` before you render, and the label, the track and its condition are created for you.
- Your game can use the number of a label: `grass` is 0, `stone` is 1. These numbers stay the same. ReaFMOD puts new labels at the end, and never moves or removes one.
- You can also put the surfaces on a parameter sheet: **Parameter Sheet** `Surface` in place of the Timeline, and **Position** `$region` in place of the condition. The sounds then follow `Surface` while the event plays.
- Conditions also take numbers: `Speed = 3`, or a range: `Speed = 3 to 5`.
- If the parameter is already in your FMOD project, search for its name behind the **+**. In an instrument it finds `Surface` for a condition, and in an event for a parameter sheet.
- Do other events use the same parameter? The window tells you which ones before you add a label to it.

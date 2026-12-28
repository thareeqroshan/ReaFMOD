# 6. Buses, banks and random pitch

[← Tutorials](README.md) · Look things up: [Rows and wildcards](rows.md)

You take the jump from tutorial 2, send it to a bus with a reverb, put it into a bank, and make every layer sound a little different each time.

**Session:** `examples/Jump/Jump.RPP`

## Steps

1. Set up the rows from [tutorial 2](layers.md): **Event Folder** `Player`, **Event** `$region`, **Audio Track** `$track`, **Position** `$position`.

2. Press **+ Add**, search for **Group Bus**, and name it `SFX`. This row stands next to the event, because a bus belongs to the project and not to an event.

3. Press **+ Add**, choose **Output Bus**, and type `SFX`. The event now goes to that bus.

4. Press **+ Add**, search for **New Bank**, and name it `Player`. Then press **+ Add**, choose **Bank**, and type `Player`.

   If your buses and banks are already in FMOD, skip the first half of steps 2 to 4. Press **▾** in the box and choose the one you want.

5. Press **+ Add**, search for **Max Instances**, and type `3`.

6. With the small **+** in the **Group Bus** row, search for **Reverb** and add it. Every effect in FMOD is in this list.

7. With the small **+** in the **Audio Track** row, add **Multi Instrument** and change its box to `$track`. With the **+** in that row, search for **Random** and set its box to `Pitch`. Then add **Amount** `2` to the **Random** row. This changes the pitch by up to one semitone up or down, because FMOD centers the range of 2 semitones.

   ![All rows for the jump, its bus and its bank](images/tutorials/mixer-1.png)

8. Press **Render to FMOD**.

   ![The event in FMOD Studio. It no longer says unassigned, because it is in a bank](images/tutorials/mixer-2.png)

## Your rows

```text
Event Folder                Player
Event                       $region
  Audio Track               $track
    Multi Instrument        $track
      Random                Pitch
        Amount              2
  Position                  $position
  Output Bus                SFX
  Bank                      Player
  Max Instances             3
Group Bus                   SFX
  Reverb                    Reverb
Bank                        Player
```

## Good to know

- Everything FMOD can hold in a place is in the list behind **+**. Type to search it.
- Turn the reverb's knobs in FMOD, where you can hear it. They stay when you render again.

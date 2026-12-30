# 6. A bus and a bank for your event

[← Tutorials](README.md) · Next: [Presets for your next project](presets.md)

You take the jump from tutorial 2, send it to a bus, and put it into a bank, so it is ready for the game.

**Session:** `examples/Jump/Jump.RPP`, from the [example sessions](README.md#get-the-example-sessions)

## Steps

1. Set up the rows from [tutorial 2](layers.md): **Event** `Player/$region`, **Timeline**, **Audio Track** `$track`.

2. Press **+ Add**, choose **Output Bus**, and type `SFX/Player`. This is the bus `Player` in the bus `SFX`, so `SFX` goes in front of the name, like a folder. The list shows the buses you have. A bus that is not in FMOD yet is marked **New**, and ReaFMOD creates it.

3. Press **+ Add**, choose **Bank**, and type `Player`. This works the same way.

   ![All rows for the jump, with its bus and its bank](images/tutorials/mixer-1.png)

4. Press **Render to FMOD**.

   ![The event in FMOD Studio. It no longer says unassigned, because it is in a bank](images/tutorials/mixer-2.png)

## Your rows

```text
Event                       Player/$region
  Timeline
    Audio Track             $track
  Output Bus                SFX/Player
  Bank                      Player
```

## Good to know

- You can search for a name directly in **+ Add**: type `pla` and choose the bus `SFX/Player`, and the **Output Bus** row is ready.
- One session with many events can fill several buses or banks: `SFX/$parenttrack` sends every event to the bus with the name of its folder track.
- Effects on the bus are your work in FMOD Studio, where you can hear them. They stay when you render again.
- If you send the event to another bus in FMOD, it stays there.

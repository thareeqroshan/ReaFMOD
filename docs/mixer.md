# 6. Routing

[← Tutorials](README.md) · [Presets →](presets.md)

The [jump event](layers.md) routed to the `SFX/Player` bus and assigned to the `Player` bank.

**Session** · `examples/Jump/Jump.RPP` · [Example sessions](README.md#get-the-example-sessions)

## Rows

```text
Event                       Player/$region
  Timeline
    Audio Track             $track
  Output Bus                SFX/Player
  Bank                      Player
```

## Setup

1. Start with the **Event**, **Timeline** and **Audio Track** rows from [Layered jumps](layers.md).
2. Choose **+ Add → Output Bus** and enter `SFX/Player`. This places the `Player` bus under `SFX`.
3. Choose **+ Add → Bank** and enter `Player`. **New** marks any bus or bank that ReaFMOD will create.

   ![The jump mapping with an output bus and a bank](images/tutorials/mixer-1.png)

4. Click **Render to FMOD** and check the event’s output and bank assignment in FMOD Studio.

   ![The jump event assigned to the Player bank](images/tutorials/mixer-2.png)

## Routing options

- Searching for `pla` in **+ Add** lists existing matches. Selecting `SFX/Player` adds the **Output Bus** row with that path.
- `SFX/$parenttrack` uses each REAPER folder track’s name as a bus name under `SFX`.
- Re-rendering preserves effects and routing changes made in FMOD Studio.

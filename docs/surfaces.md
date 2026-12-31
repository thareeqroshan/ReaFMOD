# 3. Footstep surfaces

[← Tutorials](README.md) · [Adaptive music →](music.md)

One footstep event with a `Surface` parameter. The same recordings as [Footstep variations](variations.md) now share an event.

**Session** · `examples/Footsteps/Footsteps.RPP` · [Example sessions](README.md#get-the-example-sessions)

In the [video](https://thareeqroshan.com/tools/reafmod/), the surface names come from REAPER tracks (`$track`). In this session they come from regions (`$region`).

## Rows

```text
Event                       Player/Footsteps
  Timeline
    Audio Track             $region
      Multi Instrument
        Parameter Condition Surface = $region
```

## Setup

1. Set **Event** to `Player/Footsteps`. The fixed name groups all twelve files into one event.
2. Choose **+ Add → Timeline**. Under **Timeline**, add **Audio Track** and set it to `$region`. The region names become track names.

   ![A track for each surface](images/tutorials/surfaces-1.png)

3. Under **Audio Track**, add **Multi Instrument**. Leave its name blank.
4. Under **Multi Instrument**, add **Parameter Condition** and enter `Surface = $region`.

   ![The region wildcard resolves to grass, stone and wood](images/tutorials/surfaces-list.png)

5. Check **Preview**. A new `Surface` parameter defaults to the event’s folder. The blue labels come from the region names.

   ![Surface labels and the corresponding trigger conditions](images/tutorials/surfaces-2.png)

6. Click **Render to FMOD**. In FMOD Studio, change `Surface` between plays. **Trigger Behavior** shows the condition on each instrument.

   ![The Footsteps event with three tracks and a Surface parameter](images/tutorials/surfaces-3.png)

## Adding a surface

Create a region named `snow` around a new recording. In REAPER’s **Region Render Matrix**, enable **Master mix** for that region. **Preview** shows `New: snow`.

The next render adds a track, a condition and a label. ReaFMOD appends the label so the indices for `grass` (0), `stone` (1) and `wood` (2) stay the same.

If other events share the parameter, ReaFMOD lists them before adding the label.

## Other mappings

- For a surface that changes during playback, replace **Timeline** with **Parameter Sheet** set to `Surface`. Replace **Parameter Condition** with **Position** set to `$region`.
- Numeric conditions accept a single value such as `Speed = 3` or a range such as `Speed = 3 to 5`.
- Searching for an existing parameter in **+** adds a condition under an instrument or a parameter sheet under an event.

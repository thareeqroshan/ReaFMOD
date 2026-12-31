# 1. Footstep variations

[← Tutorials](README.md) · [Layered jumps →](layers.md)

Twelve footsteps grouped into three events. Each event has four variations.

**Session** · `examples/Footsteps/Footsteps.RPP` · [Example sessions](README.md#get-the-example-sessions)

![Four regions each for grass, stone and wood](images/tutorials/footsteps-session.png)

## Event names

The session renders one file per region. The default **Event** row uses the file name pattern, `footstep_$region_$regionnumber`. Each region number is different, so the preview shows twelve events.

![The default file name pattern produces twelve events](images/tutorials/variations-1.png)

Set **Event** to `Footsteps/$region`. The folder is `Footsteps`. The region name supplies the event name.

## Rows

```text
Event                       Footsteps/$region
```

## Result

**Preview** now shows `grass`, `stone` and `wood`. Each event has a Multi Instrument with four files in its playlist.

![Three events in the Footsteps folder, each with four variations](images/tutorials/variations-2.png)

Click **Render to FMOD**, audition the events in FMOD Studio and save both projects.

![The grass event and its playlist in FMOD Studio](images/tutorials/variations-3.png)

## Other groupings

| Event row | Result |
| --- | --- |
| `Footsteps/all` | One event with all twelve files |
| `Footsteps/$region` | One event per surface |
| `$region/$regionnumber` | One folder per surface and one event per file |

A change to the event path creates new events. Earlier events remain in FMOD Studio.

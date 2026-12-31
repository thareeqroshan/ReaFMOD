# 4. Adaptive music

[← Tutorials](README.md) · [Engine loops →](engine.md)

A music event with three looping sections and separate volume controls for drums, bass and melody.

**Session** · `examples/Music/Music.RPP` · [Example sessions](README.md#get-the-example-sessions)

![Three stems, the Calm, Tense and Battle regions, and the Start, Build and Drop markers](images/tutorials/music-session.png)

REAPER renders each track as a full-length stem. Regions mark the sections and markers identify their start points.

## Rows

```text
Event                       Music/Level
  Timeline
    Audio Track             $track
      Volume Automation     $track_Volume
    Loop Region             $region
      Parameter Condition   Section = $region
    Destination Marker      $marker
```

## Setup

1. Set **Event** to `Music/Level` and choose **+ Add → Timeline**.
2. Under **Timeline**, add **Audio Track** with `$track` and **Loop Region** with `$region`.

   ![Three tracks and three loop regions in the preview](images/tutorials/music-1.png)

3. Under **Loop Region**, add **Parameter Condition** with `Section = $region`. The region names become labels on the `Section` parameter.
4. Under **Timeline**, add **Destination Marker** with `$marker`.
5. Under **Audio Track**, add **Volume Automation** with `$track_Volume`. Each track gets a parameter ranging from silence (0) to full level (1).

   ![The preview with markers, loop conditions and volume automation](images/tutorials/music-2.png)

6. Click **Render to FMOD**. In FMOD Studio, start playback and change `Section`.

   ![The Music/Level event in FMOD Studio](images/tutorials/music-3.png)

## Playback

Each section loops while its name matches `Section`. When the condition stops matching, playback continues past the loop end.

| Section | Time | Destination marker |
| --- | --- | --- |
| Calm | 0–4 s | Start |
| Tense | 4–8 s | Build |
| Battle | 8–12 s | Drop |

## Editing the timeline

- For competing jumps at the same time, FMOD uses the uppermost logic track. Higher rows in ReaFMOD map to higher logic tracks.
- Changes to region and marker positions in REAPER carry over on the next render unless the position was edited in FMOD Studio.
- **Tempo Marker** with `$tempo` imports tempo and time signature changes.
- Transitions added in FMOD Studio stay in place on subsequent renders.

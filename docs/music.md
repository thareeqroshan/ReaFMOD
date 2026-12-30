# 4. Music that follows the game

[← Tutorials](README.md) · Next: [A car engine](engine.md)

You make a music event with three sections that loop until the game asks for the next one, and with a volume for every instrument group.

**Session:** `examples/Music/Music.RPP`, from the [example sessions](README.md#get-the-example-sessions)

![Three music tracks with the regions Calm, Tense and Battle, and the markers Start, Build and Drop](images/tutorials/music-session.png)

Three tracks, rendered as stems over the whole length. The regions `Calm`, `Tense` and `Battle` are the sections, and there are three markers.

## Steps

1. Run **ReaFMOD** and change the **Event** row to `Music/Level`.

2. Press **+ Add** and choose **Timeline**. With the small **+** in the **Timeline** row, add an **Audio Track**. Leave `$track` as it is.

3. With the same **+**, add a **Loop Region**. Its box says `$region`: one loop region in FMOD for each region in REAPER, at the same time.

   ![The event with three tracks and the loop regions Calm, Tense and Battle](images/tutorials/music-1.png)

4. Press the small **+** in the **Loop Region** row, choose **Parameter Condition**, and type `Section = $region`.

   This makes a parameter called `Section` with the labels `Calm`, `Tense` and `Battle`. Every section now loops only while `Section` has its name. After that, the music goes on to the next one.

5. With the **+** in the **Timeline** row, add a **Destination Marker**. `$marker` brings all REAPER markers.

6. Press the small **+** in the **Audio Track** row and choose **Volume Automation**. Its box says `$track_Volume`: a parameter for each track that fades it from silent (0) to full (1).

   ![All rows, with markers, loop regions and automation in the preview](images/tutorials/music-2.png)

7. Press **Render to FMOD**. In FMOD Studio, press play and change `Section`.

   ![The music event in FMOD Studio](images/tutorials/music-3.png)

## Your rows

```text
Event                       Music/Level
  Timeline
    Audio Track             $track
      Volume Automation     $track_Volume
    Loop Region             $region
      Parameter Condition   Section = $region
    Destination Marker      $marker
```

## Good to know

- The order of the rows matters for one thing only: if several markers or regions could jump at the same point, FMOD uses the topmost one, and the upper row in ReaFMOD goes on the upper logic track.
- Move a region or marker in REAPER and render again: it moves in FMOD too. If you moved it in FMOD yourself, it stays where you put it.
- **Tempo Marker** with `$tempo` brings REAPER's tempo and time signature changes.
- Make transitions in FMOD, where you can hear them. ReaFMOD leaves them alone when you render again.

# 4. Music that follows the game

[← Tutorials](README.md) · Next: [A car engine](engine.md)

You make a music event with three sections that loop until the game asks for the next one, and with a volume for every instrument group.

**Session:** `examples/Music/Music.RPP`

![Three music tracks with the regions Calm, Tense and Battle, and the markers Start, Build and Drop](images/tutorials/music-session.png)

Three tracks, rendered as stems over the whole length. The regions `Calm`, `Tense` and `Battle` are the sections, and there are three markers.

## Steps

1. Run **ReaFMOD**, type `Music` into **Event Folder**, and change the **Event** row to `Level`.

2. Press **+ Add** and choose **Audio Track**. Leave `$track` as it is.

3. Press **+ Add** and choose **Loop Region**. Its box says `$region`: one loop region in FMOD for each region in REAPER, at the same time.

   ![The event with three tracks and the loop regions Calm, Tense and Battle](images/tutorials/music-1.png)

4. Press **+ Add**, choose **Parameter**, and name it `Section`. Press the small **+** in this row, choose **Labels**, and type `Calm, Tense, Battle`.

5. Press the small **+** in the **Loop Region** row, choose **Parameter Condition**, and type `Section = $region`.

   Every section now loops only while `Section` has its name. After that, the music goes on to the next one.

6. Press **+ Add** and choose **Destination Marker**. `$marker` brings all REAPER markers.

7. Press the small **+** in the **Audio Track** row and choose **Volume Automation**. Its box says `$track_Volume`: a parameter for each track that fades it from silent (0) to full (1).

   ![All rows, with markers, loop regions and automation in the preview](images/tutorials/music-2.png)

8. Press **Render to FMOD**. In FMOD Studio, press play and change `Section`.

   ![The music event in FMOD Studio](images/tutorials/music-3.png)

## Your rows

```text
Event Folder                Music
Event                       Level
  Audio Track               $track
    Volume Automation       $track_Volume
  Loop Region               $region
    Parameter Condition     Section = $region
  Parameter                 Section
    Labels                  Calm, Tense, Battle
  Destination Marker        $marker
```

## Good to know

- The order of the rows matters for one thing only: if several markers or regions could jump at the same point, FMOD uses the topmost one, and the upper row in ReaFMOD goes on the upper logic track.
- Move a region or marker in REAPER and render again: it moves in FMOD too. If you moved it in FMOD yourself, it stays where you put it.
- **Tempo Marker** with `$tempo` brings REAPER's tempo and time signature changes.
- Transitions are best made in FMOD, where you can hear them. ReaFMOD leaves them alone when you render again.

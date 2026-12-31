# 7. Presets

[← Tutorials](README.md) · [Rows and wildcards →](rows.md)

A preset stores the ReaFMOD rows with REAPER’s render source, bounds, file name pattern and format.

**Sessions** · [Footsteps](surfaces.md) and [Music](music.md) from the [example sessions](README.md#get-the-example-sessions).

## Saving a preset

1. In the Footsteps session, set up the [Surface mapping](surfaces.md#rows).
2. Open **Preset → Save preset as…**, enter `Footsteps` and click **Save**.
3. In the Music session, save the [music mapping](music.md#rows) as `Music`.

Both presets are available to all projects in the same REAPER installation.

## Applying a preset

In another REAPER project, choose **Preset → Footsteps**. This loads the rows and render settings. Track and item selections and the Region Render Matrix belong to the current project. Set those before rendering.

## Project edits

In the **Event** row, change the folder from `Player` to `Enemy`. The preset now shows **Modified**. Switching to `Music` and back restores the project’s edited Footsteps rows.

![The preset list showing Footsteps as modified](images/tutorials/presets-1.png)

| Control | Effect |
| --- | --- |
| **Save** | Updates the stored preset with the current rows and render settings. Other projects keep their settings until the preset is selected again. |
| **Revert to saved** | Discards the current project’s overrides for this preset. |
| **No preset** | Restores the project’s rows outside a named preset. |
| **Replace** | Overwrites a preset when saving under an existing name. |
| **×** | Deletes the preset from the list. The FMOD project is unaffected. |

Changing the render source or another render setting also marks the preset as modified.

## Storage

REAPER stores presets in `ReaFMOD presets.json` under **Options → Show REAPER resource path**. The project file also contains the active rows. If the preset is missing on another computer, **This project only** appears in the list. **Save preset as…** saves a local copy.

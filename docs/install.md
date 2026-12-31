# Installation

[Tutorials](README.md) · [Troubleshooting](help.md)

ReaFMOD requires REAPER 7, ReaImGui and FMOD Studio 2.03 or 2.04 on the same computer.

## ReaPack

[ReaPack](https://reapack.com) appears under **Extensions** after installation and a REAPER restart.

1. In REAPER, open **Extensions → ReaPack → Import repositories…**.
2. Paste the repository URL and click **OK**.

   ```text
   https://github.com/thareeqroshan/ReaFMOD/raw/main/index.xml
   ```

3. Open **Extensions → ReaPack → Browse packages…**.
4. Filter by `ReaFMOD`. Right-click **ReaFMOD** and select **Install**.
5. Filter by `ReaImGui`. If needed, install **ReaImGui: ReaScript binding for Dear ImGui**.
6. Click **Apply** and restart REAPER.

## Without ReaPack

1. Install [ReaImGui](https://github.com/cfillion/reaimgui) and restart REAPER.
2. Extract the [repository ZIP](https://github.com/thareeqroshan/ReaFMOD/archive/refs/heads/main.zip).
3. In REAPER, open **Options → Show REAPER resource path**. Copy the extracted `ReaFMOD` folder containing `ReaFMOD.lua` and `lib` into `Scripts`.
4. In **Actions → Show action list…**, choose **New action… → Load ReaScript…** and select `ReaFMOD.lua`.

## FMOD Studio

ReaFMOD connects to Studio’s local Script Server.

| Version | Setup |
| --- | --- |
| 2.03.13 and earlier in the 2.03 series | The server is always on. |
| 2.03.14 and later, including 2.04 | Turn on **Edit → Preferences… → Interface → Enable Script Server** and restart Studio. |

## Starting ReaFMOD

1. Open a saved project in FMOD Studio.
2. In REAPER, open **Actions → Show action list…**, select **ReaFMOD** and click **Run**.

A green dot and **Connected to** followed by the project name confirm the connection. The action list also supports a keyboard shortcut or toolbar button.

**Dock** and **Undock** switch between a docked panel and a separate window. REAPER remembers the setting.

## First render

Open `Jump.RPP` from the [example sessions](README.md#get-the-example-sessions) and follow [Layered jumps](layers.md). For other projects, set the source, bounds and file name pattern in **Render settings…**.

After rendering, save the FMOD Studio project to keep the events and the REAPER project to keep the mappings and links.

## Updates

**Extensions → ReaPack → Synchronize packages** checks for updates. Rows stay in the REAPER project. [Presets](presets.md) stay in the REAPER resource folder.

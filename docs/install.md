# Install ReaFMOD

[← Tutorials](README.md)

You need REAPER 7 and FMOD Studio 2.03 or 2.04.

## 1. ReaPack

ReaPack is REAPER's free package manager. If your **Extensions** menu already shows **ReaPack**, go to step 2.

If not, get it from [reapack.com](https://reapack.com), install it as described there, and restart REAPER.

## 2. ReaFMOD

1. In REAPER, choose **Extensions > ReaPack > Import repositories…**
2. Paste this address and press **OK**:

   ```
   https://github.com/thareeqroshan/ReaFMOD/raw/main/index.xml
   ```
3. Choose **Extensions > ReaPack > Browse packages…** and type `ReaFMOD` in the filter.
4. Right-click **ReaFMOD** and choose **Install**.
5. Change the filter to `ReaImGui`, right-click **ReaImGui: ReaScript binding for Dear ImGui**, and choose **Install**. It draws ReaFMOD's window. If it is already installed, skip this.
6. Press **Apply**, then restart REAPER.

## 3. FMOD Studio

ReaFMOD talks to FMOD Studio on your own computer, through FMOD's Script Server.

- **FMOD Studio 2.03.13 or older:** nothing to do. It is always on.
- **FMOD Studio 2.03.14 or newer:** choose **Edit > Preferences…**, open the **Interface** tab, turn on **Enable Script Server**, and restart FMOD Studio.

## 4. Start it

1. Open your project in FMOD Studio.
2. In REAPER, open **Actions > Show action list…**, find **ReaFMOD**, and press **Run**.

At the top of the window you see a green dot and **Connected to** with the name of your FMOD project. If not, the same place tells you what to do.

**Dock** at the top right puts the window into REAPER's docker, and **Undock** makes it a window of its own again. ReaFMOD opens the same way the next time.

In the action list you can also give ReaFMOD a shortcut, or put it on a toolbar.

Next: [Footsteps with variations](variations.md)

## Updates

**Extensions > ReaPack > Synchronize packages** brings the newest version. Your rows are saved in each REAPER project, and your presets in REAPER's resource folder, so an update does not touch them.

## Without ReaPack

[Download this zip](https://github.com/thareeqroshan/ReaFMOD/archive/refs/heads/main.zip), copy its folder `ReaFMOD` into REAPER's `Scripts` folder (**Options > Show REAPER resource path**), and load `ReaFMOD.lua` in the action list with **New action… > Load ReaScript…**. ReaImGui is still needed.

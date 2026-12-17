# Gaming & Entertainment Stratum

Game clients, libraries, multi-store launchers, and specialized hardware tuning utilities.

---

## Game Libraries & Ecosystems

- **Steam Games**:
  - *NTE: Neverness to Everness* (Open World RPG)
  - *THE FINALS* (Multiplayer FPS)
  - *Battlefield™ 6* (Tactical FPS)
  - *Counter-Strike 2* (Competitive Tactical Shooter)
  - *Bodycam* (Photorealistic Shooter)
  - *Tom Clancy's Rainbow Six Siege* (Tactical CQC Shooter)
  - *PEAK* (Climbing / Action)
  - *Turbo Overkill* (Cyberpunk Retro FPS)
  - *STRAFTAT* (1v1 Arena Shooter)
  - *The Forest* (Survival Horror)
  - *Silly Linguine Cat Simulator Deluxe Online* (Casual Physics)
- **VR & Customization**: SteamVR, Wallpaper Engine.
- **Alternative Launchers**:
  - **Heroic Games Launcher**: Epic Games library (*Fortnite*)
  - **HoYoPlay**: *Genshin Impact*
  - **Horizon Launcher** + **Prism Launcher**: Minecraft (see [`../minecraft/`](../minecraft/))
  - **Xbox App**: PC Game Pass
  - **Ubisoft Connect**
  - **Roblox**

---

## Development & Utility Stacks

- **Game Engine**: Godot Engine 4.x
- **Mobile Capture**: scrcpy (low-latency device mirroring)
- **Hardware Telemetry & Diagnostics**: HWiNFO64, OCCT, DDU
- **Peripherals**: Logitech G HUB, Mouse sensitivity converters

---

## Included Declarations

- [`steam.yaml`](steam.yaml): Steam game catalog, AppIDs, and categories.
- [`launchers.yaml`](launchers.yaml): Multi-store manifests (Heroic, HoYoPlay, Horizon, Prism Launcher, Xbox, Ubisoft).
- [`tools.yaml`](tools.yaml): Hardware monitoring, engine tools, and peripheral tuning.
- [`settings.json`](settings.json): Low-latency game settings and the OBS recording setup, per settings file.
- [`bf1-user.cfg`](bf1-user.cfg): Battlefield 1 `user.cfg` (141 fps cap, no triple buffering, render-ahead 1).
- [`bf6-user.cfg`](bf6-user.cfg): Battlefield 6 `user.cfg` (no depth of field or motion blur, FPS counter).
- [`Set-GameSettings.ps1`](Set-GameSettings.ps1): Applies `settings.json` to this PC.

---

## Game and Recording Settings (desktop)

Tuned for the desktop: Ryzen 5 5600X, RTX 3070, 1920x1080 144 Hz G-Sync monitor. The goal is the lowest input lag without tearing, and clean 60 fps OBS clips of Battlefield 1.

### Apply

Close the games and OBS first; each writes its settings back when it exits, and the script skips any target whose process is running.

```powershell
.\Set-GameSettings.ps1 -WhatIf                        # show every key that would change
.\Set-GameSettings.ps1                                # apply all targets
.\Set-GameSettings.ps1 -Only bf1-usercfg, bf1-profile # apply some targets
```

Only the listed keys change. Text formats keep the rest of each file, its encoding and its line endings; the OBS JSON files are written back as indented UTF-8, which OBS reads the same. Each changed file gets a `<file>.<yyyyMMdd-HHmmss>.bak` copy first. A file that does not exist yet (game never started) is reported as `[MISSING]` and skipped; BF1's `user.cfg` is the exception and is created when the game folder exists. Paths use tokens (`{DOCUMENTS}`, `{STEAM}`, `{BF1}`, `{OBS_PROFILE}`, ...) and wildcards for per-account folders, so no account IDs are stored here.

| Target | File | Format |
|---|---|---|
| `obs-global`, `obs-profile` | `%APPDATA%\obs-studio\global.ini`, profile `basic.ini` | INI |
| `obs-encoder` | profile `recordEncoder.json` | JSON |
| `obs-bf1-capture` | scene collection JSON, source "BF1 video" | OBS source settings |
| `bf1-usercfg` | `<BF1 install>\user.cfg` | whole file |
| `bf6-usercfg` | `<Steam library>\steamapps\common\Battlefield 6\user.cfg` | whole file |
| `bf1-profile`, `bf6-profile` | `Documents\Battlefield *\settings\PROFSAVE_*` | `key value` |
| `bodycam`, `the-finals`, `fortnite`, `r6-siege` | `GameUserSettings.ini` / `GameSettings.ini` | INI |
| `cs2` | `Steam\userdata\*\730\local\cfg\cs2_video.txt` | Valve KeyValues |
| `horizon` | `%APPDATA%\horizon\options.txt` | `key:value` |

### Rule for every game

**Cap just below 144 fps, G-Sync on, V-Sync On in the NVIDIA Control Panel and off in the game.** Use Reflex where the game has it (it caps itself); otherwise use the game's own cap at 140-141. **Exception: a game the CPU can't hold near 140 (BF6 on the Ryzen 5 5600X) gets a lower in-game cap that the CPU can hold in big fights**, because a CPU pinned at 100% gives uneven frame times and stutter. Never run uncapped: with V-Sync on it triples the input lag, and with V-Sync off it tears without being any quicker.

Measured on this PC with PresentMon (click-to-photon latency, 2026-12-08), in Minecraft (Horizon), because EA AntiCheat blocks PresentMon while BF1 runs:

| Setup | fps | Click to screen, average | Worst 5% |
|---|---|---|---|
| **Cap 140, NVIDIA V-Sync on (chosen)** | 140 | **10.4 ms** | 13.8 ms |
| Uncapped, NVIDIA V-Sync on | 143 | 32.1 ms | 34.4 ms |
| Uncapped, V-Sync off (tearing) | 247 | 12.0 ms | 15.9 ms |

Uncapped with V-Sync off was no faster because the GPU then runs at 100% and frames queue up; the cap keeps that queue empty. To repeat the test, use PresentMon's console build from an elevated prompt (`sudo`) and click about once a second for 30 s per setup.

### Why these values

- **G-Sync + V-Sync + a cap below 144.** G-Sync only works while the frame rate stays under the refresh rate. V-Sync On (in the NVIDIA Control Panel, off in games) only catches the rare frame that goes over, and a cap at 141 keeps frames from piling up in V-Sync's queue, which is where its input lag comes from (see the table above).
- **Games with NVIDIA Reflex** (THE FINALS, Fortnite, R6, CS2) have their in-game cap off: Reflex with G-Sync and V-Sync caps itself at about 138 fps with lower lag than any other limiter.
- **Battlefield 6** is CPU-bound on this PC. On 2026-12-10, in a match on Low settings, all 12 CPU threads sat at 100% while the RTX 3070 ran at about 60% with 5 GB of VRAM used. Reflex's own 138 cap doesn't help when the CPU can't reach it, so BF6 uses its in-game limiter at **100 fps** with Reflex **On + Boost**, Future Frame Rendering off (it raises fps but adds a frame of lag) and frame generation off. Shadows, ambient occlusion, reflections, volumetrics and weapon depth of field are on their lowest settings: they cost CPU draw calls and add visual noise in fights. The game's menu can't turn shadows off completely, and `user.cfg` doesn't force it either, because nobody has confirmed that the current BF6 build still reads those commands or that EA's anti-cheat accepts them. `user.cfg` only repeats depth of field off, motion blur off and the FPS counter; if a patch stops BF6 reading it, the menu settings above still apply. The **Simple** performance overlay is on (`PerformanceOverlayEnum 1`, inferred from the menu: it changed from 0 to 1 when the overlay was switched on): if it holds 100 in full 64-player fights with CPU time to spare, raise the cap in steps of 10; if it drops below 100, lower it. Also keep RAM free while playing (16 GB is BF6's minimum): close Discord, Steam's browser windows and the Claude app, and don't run video renders or scans at the same time.
- **Games without Reflex** cap themselves: BF1 at 141 (`GameTime.MaxVariableFps`), Bodycam at 141, Minecraft (Horizon) at 140.
- **Battlefield 1:** DX11, no triple buffering, render-ahead 1, motion blur and lens effects off. Mesh and shadows on Medium for steadier frame times in big fights. BF1's limiter is average-based, so frame times wobble a little; NVIDIA's limiter was tested instead and did worse, so the game's cap stays.
- **OBS:** advanced output, NVENC H.264, CQP 18, preset P6, Hybrid MP4, 1080p60, one audio track (no mic). A 60 s replay buffer (up to 2 GB of RAM; `Ctrl+F11` saves a clip), `Ctrl+F9` / `Ctrl+F10` start and stop recording. "Limit capture framerate" on the BF1 game capture and Above Normal process priority keep OBS from fighting the game for the GPU. CQP 18 is about 41 GB per hour of recording.

Test result (BF1 at 141 fps with OBS recording): 0.0-0.2% encoding and rendering lag, clean 60 fps files, GPU time about 2.7 ms of the 7.1 ms frame budget.

### Manual steps (not in a settings file)

- **NVIDIA Control Panel**
  - Set up G-SYNC: enabled for full screen mode.
  - Manage 3D settings (global): Vertical sync **On**, Low Latency Mode **On**, Max Frame Rate **141**, Power management mode **Prefer maximum performance**.
- **OBS**
  - Run as administrator: `obs64.exe` > Properties > Compatibility > **Change settings for all users** > Run this program as an administrator. The per-user checkbox did not work. As administrator, OBS gets GPU priority over the game ("D3D11 GPU priority setup success" in the log).
  - Start the replay buffer each session, or add `--startreplaybuffer` to the OBS shortcut's target.
- **Counter-Strike 2:** check that FidelityFX Super Resolution shows "Disabled (Highest Quality)".
- **Genshin Impact:** settings live in an encoded registry value, so set them in the game: FPS at the highest option, V-Sync off, motion blur off.

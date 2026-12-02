# What Banana Pocket gives an emulator, and what it expects back

This is the contract between the menu and any program that plays a game — on the Retroid Pocket Classic, that is
RetroArch and its cores. Keep to it and the rest of Banana Pocket (sleep, the volume keys, the logs, the settings) works
around the emulator without knowing it.

## Starting

`systems.conf` names a `run` command per system, with `%ROM%` the game's path (quoted) and `%SYSTEM%` the system's
id. The commands are the launchers in `/usr/libexec/banana/`: `run-retroarch <core> <rom>` for every RetroArch system
(the PlayStation's SwanStation/PCSX-ReARMed and the Dreamcast's Flycast are set up inside it, keyed on the core that
runs), and `run-port` for PortMaster.

Before the launcher runs, banana-ui has:

- released the sound device (`Sound::release()`; the worker reopens it on the menu's next cue); the panel stays its own — the
  compositor keeps DRM master and the game joins it as a Wayland client — and the input devices stay open;
- set the system's clock profile (`banana-perf`, the `perf` in `systems.conf`);
- written the game's pid to `/run/banana/game.pid`;
- exported `BANANA_ROM` and `BANANA_SYSTEM` (the system's id, what `run-retroarch` reads for its per-system core),
  and, where set by the kernel command line (`banana.top=`), `BANANA_TOP`.

The launcher runs in its own session (`setsid`), with signals at their defaults and `/data` as the card.

## The hardware, as an emulator sees it

| | |
|---|---|
| The panel | Through **`banana-ui`'s compositor**, which holds DRM master on the `msm` card (`/dev/dri/card1`) for the whole session and page-flips on vblank. RetroArch is one of its Wayland clients, so **everything** it draws -- the game, its menu, the OSD, the widgets -- is composed in the landscape shape the user is looking at and reaches the portrait panel (the plane cannot rotate) one of two ways: a Vulkan core (except `mupen64plus_next`) draws already turned -- `run-retroarch` sets `video_rotation 3` and writes `/run/banana/upright`, and the compositor presents that buffer as it is -- while a GL core keeps `video_rotation 0` and `banana-ui`'s EGL pass turns it. The CRT/LCD mask and colour profile in Settings > Shaders are drawn by the display after that, so they stack with any RetroArch shader. |
| GPU | The Adreno a613 through Mesa's freedreno (A6xx), EGL on GBM, OpenGL ES 3.2, and **Turnip** (Mesa's freedreno Vulkan; Vulkan 1.0 on this part, the a6xx gen1 low block having no hardware multiview). SwanStation's Vulkan renderer runs at 60 fps at 4x through it. Software rendering is fine for the lighter cores. |
| Touch | evdev; the panel's touchscreen is the FT5452, the only one, so its events are screen 0. It reports the panel's own (unrotated) axes, so coordinates need the same turn as the picture. |
| Buttons | evdev, one device: the MCU's `banana-pad` gamepad (the board DT binds `banana,pad`; `rsinput` is built but unbound). A = `BTN_EAST`, B = `BTN_SOUTH`, X = `BTN_NORTH`, Y = `BTN_WEST`, d-pad = `BTN_DPAD_*`, L/R = `BTN_TL`/`BTN_TR`, L2/R2 = `BTN_TL2`/`BTN_TR2`, Start/Select = `BTN_START`/`BTN_SELECT`, F = `BTN_MODE`. Read it, never grab it (`EVIOCGRAB`): bananad reads the same device for the power button and the volume keys. The volume keys (`KEY_VOLUMEUP/DOWN`) and F + volume (brightness) are bananad's; ignore them. In a game the volume keys are still bananad's: it drives the amplifier and writes the level into RetroArch's own message line. `F` is RetroArch's menu button in a game, so brightness there is Select+volume, not F+volume. |
| Sound | ALSA device `default`, which is **PipeWire** (`bananad` writes `/run/banana/asound.conf`; `/etc/asound.conf` points at it). The card is the WCD937x codec with one mono AW88166 amp through the AudioReach (`q6apm`) DSP; **PipeWire + WirePlumber** own it and ACP brings it up from the RPC's UCM2 profile, so the menu, RetroArch and BananaTube all mix through the server and nothing hands the DSP's single frontend over. Three q6apm rules: the DSP takes an FE<->BE switch only while that front-end's graph is closed (the server re-applies the UCM verb immediately before it opens the PCM), the sink must not idle-suspend (it stays `RUNNING`), and a core can abort (`SIGABRT`, exit 134) if a stream open races a graph teardown -- `run-retroarch` retries the start on 134. |
| CPU | Six Cortex-A55 (`policy0`) and two Cortex-A78 (`policy6`); `banana-perf` sets every policy before the game starts. An emulator that lowers a policy's `scaling_max_freq` must put it back on exit. |
| Clock | The kernel's; the time zone is in `TZ`. |

## While it runs

- **Sleep**: a short power press (there is no lid on this handheld) sends `SIGSTOP` to the game's process group,
  then suspends; on waking, `SIGCONT`, within a millisecond of the kernel returning. The emulator sees nothing but a
  gap in time: don't drop audio on a timing jump, and don't treat a vblank that took seconds as an error. The sound
  server is stopped for the sleep, so the game's audio stream dies with it; once the server answers on ALSA again
  (~1.7 s), `bananad` sends `AUDIO_REINIT` down the game's stdin and the driver starts again. **Fast wake audio**
  (Settings > Sleep & power, `wake_audio_fast` in `banana/bananad.conf`, off by default) keeps the server running
  through the sleep instead: the game's stream never goes away, so sound is there on the first frame, at ~12 mA more
  while asleep. The panel comes back on
  through `Display::restore()` on the fd banana-ui already holds: it re-asserts DRM master, re-modesets and re-arms
  the compositor, so nothing is closed or reopened on wake.
- **Quitting**: a hotkey of RetroArch's own (F + Start; `quit_press_twice` is off). On exit, banana-ui reaps the
  game, keeps the panel it never gave up, redraws the menu and records the play (anything over 5 s). Exit code 0 is a
  normal quit; anything else is logged.
- **Shutdown while playing**: a long power press or an empty battery sends `SIGTERM` to the process group and waits
  up to 5 s for saves to be written before powering off. Write saves on `SIGTERM`.

## Where things go on the card

| | |
|---|---|
| Games | `/data/roms/<system>` (`folder` in `systems.conf`); `.zip` ROMs are the emulator's to read |
| BIOS files | `/data/bios` |
| Saves and states | `/data/saves/<core>/`, `/data/states/<core>/` (RetroArch sorts both per core, not per system: `sort_savefiles_enable`, `sort_savestates_enable`) |
| RetroArch's own files | `/data/retroarch` (config, remaps, core options, playlists; `HOME`/`XDG_CONFIG_HOME` point there, never the read-only root) |
| Logs | `/data/banana/logs/retroarch.log` (the one thing worth having after a game that would not start) |
| Screenshots | `/data/screenshots` |

### Controller remaps and per-game options

Banana Pocket has no remap screen of its own: RetroArch's are the UI, and they persist on the card.

- **Per core:** in a game, RetroArch's menu > *Settings > Input > RetroPad Binds*, then *Save Remap File*. It writes
  `/data/retroarch/remaps/<Core>/<Core>.rmp` and RetroArch loads it for that core from then on. Banana Pocket's own Dreamcast
  shoulder swap is one of these (see *The Dreamcast*); `run-retroarch` writes it only when the core has **no** remap
  yet, so a remap saved from that menu -- including one that moves the shoulders elsewhere -- survives every launch.
- **Per game:** the same menu's *Save Game Remap File* writes `/data/retroarch/remaps/<Core>/<Game>.rmp`, which
  overrides the core's remap for that game only. Delete the `.rmp` to go back to the core's.
- **Per-game core options:** RetroArch's *Quick Menu > Core Options > Manage Core Options > Save Game Override* writes
  `config/<Core>/<Game>.opt` beside Banana Pocket's per-core `.opt`. Both are under `/data/retroarch`, so neither is lost on
  an update.
- `Settings > System > Back up settings` includes `retroarch/remaps`, so a controller layout survives a restore.
  Per-game/core `.opt` files are not in it (they are easy to recreate, and can be large).

Everything under `/usr` is read-only. `run-retroarch` forces the keys a picture and a sound depend on at every
start (`video_driver`, `video_context_driver`, `input_driver`, `audio_driver`, `audio_device`, `video_monitor_index`
on a one-panel handheld, `midi_driver = null`, `config_save_on_exit`, `quick_menu_show_core_options_flush`), because
RetroArch writes `retroarch.cfg` back when it quits and one trip through its own menus otherwise leaves a value the
handheld cannot use. What the user changes in RetroArch's own menu is kept: RetroArch saves `retroarch.cfg` on quit
and flushes a core's options to its `.opt` as the core unloads (on their own; the manual *Save Core Options* item is
also shown, where Banana Pocket used to hide it). **Quick resume** (Settings > RetroArch) is on by default: RetroArch
saves an automatic state when a game quits and loads it when the game starts again (`savestate_auto_save` and
`savestate_auto_load`, which `run-retroarch` keeps in step).

## Settings

Settings > RetroArch holds, per system, the core (`core.<system>` in `banana/settings.conf` — another installed
core instead of `systems.conf`'s, e.g. mGBA for the Game Boy Advance for its RetroAchievements). Shaders, VSync, integer
scaling and the audio buffer are RetroArch's own: its menu sets them per core and per game (or `retroarch.cfg`), and a
change made there is kept.

A single **game** overrides both: **X** on a game in the library opens its own Game options (the emulator and the
shader), kept in `banana/pergame.conf`. The same page has **Save states**, which lists the states the game has
(`banana/states`, RetroArch's savestate directory, sorted per core): A deletes one (press A again) and Y keeps a
timestamped backup copy beside it, which RetroArch's own slot handling ignores. `banana-ui` exports the pair for the
game it starts (`BANANA_CORE`, `BANANA_SHADER`) and `run-retroarch` prefers them over the system's `core.<system>` and
the global shader; a game with neither follows the system, exactly as before. The shader is RetroArch's global preset, a reference
to one of the image's **Slang** presets in `/usr/share/libretro/shaders/slang` (copied to the card they were hundreds
of MB of small files in exFAT's large clusters and a long first start). Slang, not GLSL: the game's video driver is
Vulkan, whose shader backend is Slang, and a GLSL preset under it crashes RetroArch (a backend mismatch).

**Screen frames** (Settings > Frames) are drawn by `banana-ui`'s compositor on the overlay plane, around RetroArch games
and ports, and the game's window is sized to the frame's hole, so RetroArch's aspect, integer and shader settings all
still apply inside it. `bezels` in `banana/settings.conf` (on by default) is the master switch. A game's own choice
(its Game options, or the pause menu's *Frame* row) comes first, then the system's (`frame.<system>`). Left at their
defaults, Game Boy, Game Boy Color and Game Boy Advance show SkyWalker541's CC0 console art
(`/usr/share/banana/overlays`, licence beside them) and every other system shows nothing. The *Banana* frame is drawn
from the active theme for any system; a launch with one turns RetroArch's integer scale off so the picture fills the
hole, and puts the card's value back afterwards. `frame_brightness` dims a frame; the panel is OLED.

RetroAchievements: the account from the first-time setup (`banana/accounts.conf`) is written into `retroarch.cfg`
as its name, but its password and the token RetroArch gets with it go in a config appended from `/run`, never in
`retroarch.cfg`, which file sharing shows. **Badges** are on (`cheevos_badges_enable`): the menu's achievement toast
shows the PNG RetroArch downloads per achievement, in `thumbnails/cheevos/badges` on the card.

### What the menu learns from a game

RetroArch's unlock path draws its own widget and stops there -- nothing outside the process knows an achievement was
won, so the menu could only show it the next time the game was opened. `buildroot/patches/retroarch/0013` writes two
files from where RetroArch already has the information, both in the runtime directory the launcher names:

* `BANANA_RA_CHEEVOS` (default `/run/banana/cheevos`), one tab-separated line per unlock: `unlocked`, `total`, `title`,
  `description`, `points`, `rarity`, and the full path of the badge PNG. The menu's toast is built from these lines and
  the badge is drawn in the tile. It is written before `rcheevos_award_achievement()`, so turning RetroArch's own
  in-game widget off (`cheevos_visibility_unlock`) does not turn the menu's toast off with it.
* `BANANA_RA_CHEEVOS_SET` (default `/run/banana/cheevos-set`, patch `0016`), the game's whole core set, locked and won (not its extra subsets, and not RetroAchievements' "Unsupported Game Version" placeholder, id ≥ 101000000, which is also never counted or toasted),
  one tab-separated line per achievement: `id`, `unlocked` (0/1), `points`, `rarity`, `title`, `description`, and the
  full path of the unlocked badge PNG (the locked picture is the same name with `_lock` before `.png`). It is written
  as the game loads and at each unlock, to a temporary file renamed into place. After a game the menu copies it to
  `/data/banana/cheevos/<system>/<rel>.tsv`, which the game page reads.
* `BANANA_RA_PROGRESS` (default `/run/banana/ra-progress`), the game's `"<unlocked> <total>"`, written at each unlock and
  once as the game loads. The menu's per-game card reads it (`library.cpp`), and it used to have no writer at all. The
  home shelf sums it over a system's games (only the games the emulator has said a total for) and shows the total on
  the system's card (`sys.achLabel`; a system with none reads as no block, not 0%).

Both are only ever written by RetroArch. A missing file, a full card or an unwritable `/run` writes nothing, and the
game carries on: nothing about this changes the emulator's own behaviour.

`banana-ui` sets both environment variables for the game it starts (`run-retroarch` and RetroArch inherit them), unlinks
the files before the game and reads `cheevos` after it, queuing one toast per line. A **system-wide hook** exists beside
them:
`/run/banana/toast`, one line `"<glyph>\t<title>\t<body>"` (glyph 0 "i", 1 a tick, 2 a cross), which anything can
write -- an update, a Wi-Fi join, the account check -- and the menu reads on its next pass.

## The PlayStation

`run-retroarch` picks the core from `core.psx`: **SwanStation** (DuckStation's libretro core, the default) or
**PCSX-ReArmed** (the fallback if SwanStation is not installed). SwanStation's renderer is its own option; Banana Pocket
writes **Vulkan at 4x** (1280x960, already past the 4:3 area on the 1240x1080 panel), which runs at 60 fps through
Turnip -- where its software renderer and the freedreno OpenGL path both fell short, and where 5x only adds a
downscale pass. PCSX-ReArmed is the ari64 dynarec with its NEON rasterizer, the lighter of the two. RetroArch's
integer scaler is off for SwanStation, which fills its own 4:3 viewport. A core override saved from RetroArch's own
menu can't take the panel settings away: `run-retroarch` drops `video_monitor_index` and `stdin_cmd_enable` from it.

`run-retroarch` runs **every** core on Vulkan (the a613 through Mesa's Turnip) -- except Dreamcast, below: the games and their shaders share
one driver, whose shader backend is Slang. A core that asks for OpenGL -- the N64 core's GLideN64 -- is no problem:
RetroArch forces `glcore` for that core by itself (a libretro core's hardware context comes from the video driver,
and `gfx/video_driver.c` switches to the one the core's context asks for), so N64 keeps its GL and the rest run on
Vulkan. A machine with no Turnip (the QEMU test's virtio GPU) has no Vulkan device, so `run-retroarch` falls back to
GL there (it checks the device tree's `qcom,sm4450`). The *context* driver is the Wayland one, because the game is a
client of `banana-ui`'s compositor: `vk_wayland` for Vulkan (the Wayland surface Turnip's `VK_KHR_wayland_surface`) and `wayland` for GL, in
place of the `khr_display`/`kms` pair it used when it took the panel itself. That also means the vulkan-loader must
be built with Wayland WSI (`BUILD_WSI_WAYLAND_SUPPORT`) and Mesa with the `wayland` platform, or the instance has no
`VK_KHR_wayland_surface` and RetroArch gives up on the video driver and exits -- the game is back in the menu before
it starts.

## The Dreamcast

**Flycast** is the core (`systems.conf`'s `[dreamcast]`, run by `run-retroarch flycast`). It needs a real BIOS --
`dc_boot.bin` and `dc_flash.bin` in `bios/` on the card -- and reads `.chd`/`.gdi`/`.cdi` images. Master System
and Game Gear are not Flycast: they share the Mega Drive's Genesis Plus GX core (`systems.conf`'s `[mastersystem]`
and `[gamegear]`). Four things are Banana Pocket's rather than the core's:

- **Vulkan, rendered straight to memory, scanned out as drawn.** Flycast is the heaviest core here. It runs on
  Vulkan (Turnip) like the rest, with two things of its own. `run-retroarch` sets `TU_DEBUG=sysmem` for it: with
  the a613's default tiled (GMEM) rendering Crazy Taxi at 1280x960 fell to ~13 fps, and rendering straight to memory
  holds it at 60. And like every Vulkan core, RetroArch draws the frame already turned for the panel, so banana-ui
  puts it on the display plane with no rotate pass. That pass waited for Flycast's frame, and the two together missed
  vblanks (choppy sound, 55-60 fps). That is why Dreamcast used to run on `glcore`, as ROCKNIX runs it on this SoC.
- **The triggers are on the shoulders.** The Dreamcast's L/R are analogue *triggers* (Crazy Taxi's brake and
  accelerator), and Flycast reads them from the RetroPad's **L2/R2**, not its L/R -- which it reads as the Dreamcast's
  digital C/Z (`shell/libretro/libretro.cpp`, `lt[port] = get_analog_trigger(..., RETRO_DEVICE_ID_JOYPAD_L2)`).
  `run-retroarch` writes a core remap (`/data/retroarch/remaps/Flycast/Flycast.rmp`) swapping the two shoulder pairs,
  so **L1/R1** work them, and leaves it alone once RetroArch has one (RetroArch rewrites that file itself whenever a
  core remap is active). Two traps in its format: a remap file spells its keys `input_playerN_btn_<name>`, the
  *opposite* order from an autoconfig's `input_playerN_<name>_btn`, and its values are RetroPad ids (L=10, R=11,
  L2=12, R2=13) rather than physical button indices.
- **No analogue stick.** The RPC is a stickless slate, so the d-pad drives the emulated left stick (RetroArch's
  "Analog to Digital", `input_player1_analog_dpad_mode=1`, which `run-retroarch` sets), and **F + B** toggles it while
  a game runs -- bananad writes `TOGGLE_ANALOG_DPAD` to RetroArch's command FIFO, the command the RetroArch patch
  adds.
- `Flycast.opt` (`/usr/share/banana/cores/`, written once by `run-retroarch` into the core's own config) is mostly
  ROCKNIX's for this SoC: 1280x960 (twice native), no texture upscaling, the fast alpha sorting, no anisotropic filtering, the renderer
  on its own thread, and **auto skip frame on** (`some`) so a frame the a613 cannot draw is dropped rather than
  stalling the emulation thread.

## The ZX Spectrum

**Fuse** is the core (`systems.conf`'s `[zxspectrum]`, run by `run-retroarch fuse`, with no per-core setup of its
own). It is a software core, the lightest of the computers, so the system's
`perf` is `powersave` -- the A55 cluster alone, no A78s woken for it. It loads tapes (`.tzx`, `.tap`), snapshots
(`.z80`, `.sna`, `.szx`), disks (`.dsk`, `.trd`, `.scl`), `.rzx` recordings, and a `.zip` of any of them
(libspectrum reads through libretro-common's VFS, so an archive is opened in place).

The Spectrum expects a **keyboard**, which this handheld has not: the core maps the RetroPad to a Kempston-style pad
for user 1 by default, so the d-pad and A/X/Y (fire) play the many joystick games, and **SELECT** raises the core's
own on-screen keyboard for the ones that want a typed command (L1/R1 are RETURN and SPACE). RetroArch's own Controls
and Core Options change all of it. The machine is a core option too (`fuse_machine`, 48K by default); the 48K, 128K,
+2 and +3 are built into the core, while the Pentagon and Scorpion clones need their ROMs in `bios/fuse`
(RetroArch's system directory, the core's `fuse/` subdirectory), which is what `systems.conf`'s comment above the
system says.

Fuse takes no RetroAchievements (its `.info` has memory monitoring off), so the only setting that touches it is the
core pick, which is not offered: it is the one Spectrum core in the image.

## The PC Engine, the Atari 2600 and the Commodore 64

Three more systems run their libretro cores through `run-retroarch` with no per-system setup of their own:

- **PC Engine / TurboGrafx-16** (`[pcengine]`, `mednafen_pce_fast` -- Beetle PCE Fast): HuCards and PC Engine CD. A
  CD game needs its System Card BIOS in `bios/` (RetroArch's system directory): `syscard3.pce` (Super CD-ROM2)
  for most games, `syscard2.pce` or `syscard1.pce` for the older ones. A PCE pad is a d-pad and two buttons, which is
  what this handheld has.
- **Atari 2600** (`[atari2600]`, `stella2014`): one stick and one button -- the whole Atari 2600 pad -- on Stella
  2014, the libretro port's own lightweight build rather than the later full Stella.
- **Commodore 64** (`[c64]`, `vice_x64` -- VICE's x64 machine): disks (`.d64`), tapes (`.t64`/`.tap`) and cartridges
  (`.crt`) load straight from the file. The d-pad and A drive the joystick; SELECT raises RetroArch's keyboard, and
  VICE's own on-screen keyboard is there too, for the games that want a typed command.

All three are software cores, so their `perf` is `powersave` (the A55 cluster alone). None takes RetroAchievements,
and none needs a Settings row: each is the one core the image ships for its system.

## The handhelds and the Sega add-ons

Five more shelves, all through `run-retroarch` with no per-system setup:

- **Neo Geo Pocket** (`[ngp]`, `mednafen_ngp` -- Beetle NeoPop): the Pocket and the Color. One clicky stick, two
  buttons and a menu button; no BIOS.
- **WonderSwan** (`[wonderswan]`, `mednafen_wswan` -- Beetle WonderSwan): the WonderSwan and the Color. Its pad is a
  d-pad turned 45 degrees, which the core maps from the RetroPad's; no BIOS.
- **Atari Lynx** (`[atarilynx]`, `handy`): needs the Lynx boot ROM `lynxboot.img` in `bios/` (RetroArch's
  system directory).
- **Sega 32X** (`[sega32x]`) and **Sega CD** (`[segacd]`): no new core -- the 32X is the Mega Drive's PicoDrive and
  the Sega CD is Genesis Plus GX (the more accurate Mega CD core, where the Mega Drive's own shelf is PicoDrive).
  The Sega CD needs a BIOS in `bios/`: `bios_CD_U.bin`, `bios_CD_E.bin` or `bios_CD_J.bin` for the region.

The three handheld cores are software and light (`powersave`); the 32X is the heavy one of the set (`performance`)
and the Sega CD sits at `balanced`. None takes RetroAchievements.

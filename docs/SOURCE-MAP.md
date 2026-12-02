# Source map: where to start reading

A snapshot of the main entry points in the core source files, taken at `1aa480e` (2026-12-02).
Line numbers drift; re-check the symbol before editing (`rg -n 'SymbolName' <file>`). For a fresh
list of every function definition, run `make agent-map` (it prints the raw matches).

Sizes are lines at the same commit.

## `ui/src/main.cpp` (1752)

- `onSignal` 217; `main` 356. Startup, the menu loop and the `poll()` dispatch live here.
- The headless harness (`runHeadless`) is in `ui/src/headless.cpp:7`.
- The boot animation and the iris into the menu are in `ui/src/boot_anim.cpp`: `showFrame` 6,
  `playSplash` 69, `Iris` 116.

## `ui/src/kms.cpp` (1019)

- Buffers: `propId` 46, `makeBuf` 55, `freeBuf` 90, `turn` 144 (the 4x4 transpose).
- Planes and modeset: `findPlanes` 152, `atomicModeset` 207, `openSingle` 264, `restore` 408,
  `sleepOff` 433, `close` 694.
- Present: `present` 722, `commitFrame` 801, `presentGame` 868, `frameSet` 902,
  `showMenu` 987, `blank` 999, `handleEvents` 1004.
- Overlay cards: `overlayCardBegin` 874, `overlayCardTurn` 886, `overlayCardFb` 897.
- Shaders: `shaderSetColor` 631, `colorRebuild` 641, `applyGamma` 669, `shaderRecompose` 928,
  `shaderRebakeFrame` 941, `shaderSetMask` 953, `shaderSetIntensity` 976.

## `ui/src/soft.cpp` (686)

- `upload` 157, `beginScreen` 184, `bounds` 198, `resolve` 214, `addDirty` 243,
  `redraw` 262, `endScreen` 283.
- Draw: `draw` 324, `fill` 329, `mosaic` 334, `doMosaic` 340, `fade9` 355, `doFill` 410.
- Resample: `vertical` 454, `columns` 486, `sample` 504, `blitRuns` 540, `doDraw` 585.

## `ui/src/sound.cpp` (593)

`load` 134, `reload` 189, `play` 215, `warm` 229, `setScreenOn` 247, `setBgm` 258,
`setBgmGain` 276, `release` 283, `run` 311.

## `ui/src/library.cpp` (1234)

- Apps: `appDirs` 167, `scanApps` 213.
- Definitions and looks: `loadDefs` 344, `loadLooks` 381, `lookOf` 423.
- State: `loadState` 430, `saveFavs` 489, `saveStats` 498, `saveOverrides` 543.
- Scanning: `roots` 641, `watchDirs` 670, `scan` 690, `countMatches` 784, `arrange` 794,
  `recordPlay` 931.

## `ui/src/settings.cpp` (3629)

- Setup: `setVariant` 225, `build` 324, `load` 471, `refreshInfo` 567, `open` 635,
  `openGame` 657, `save` 781, `press` 1002.
- Rendering: `renderGroups` 1703, `render` 1812, `renderNetworks` 2325,
  `renderKeyboard` 2398, `renderUpdates` 2559, `renderStates` 3018, `renderSetup` 3501.
- Updates and input: `update` 1961, `keyboardKey` 2194, `scanStates` 2887.
- Setup wizard and QR: `openSetup` 3312, `openQr` 3423, `renderQr` 3478.

## `system/bananad/bananad.c` (3084)

- Helpers: `say` 113, `read_int` 212, `ui_pid` 371, `overlay_show` 397, `headphones_in` 429.
- Power: `wake_key_press` 485, `wake_reason` 688, `wake_only_power` 786, `suspend_now` 1038,
  `shutdown_now` 1310, `power_update` 2511.
- Audio: `mixer_open` 1354, `volume_apply` 1426, `volume_save` 1483, `volume_restore` 1507,
  `mixer_get` 1633.
- Panel: `brightness` 2182, `dim` 2293.
- Battery and charger: `battery_state` 2374, `charger_online` 2401, `battery_charge_uah` 2760,
  `battery_pct_any` 2782, `battery_discharging_pct` 2802.
- Vibrator: `vibrator_load` 2430, `vibrate` 2463.
- Uevents and input: `uevent_open` 2533, `uevent_read` 2592, `main` 2891.

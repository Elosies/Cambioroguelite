# Chapter 15 — Export

Matches files: `export_presets.cfg`, `project.godot`

> Installing export templates and creating the Windows preset are explained step by step in
> [`../instructions/14_export_and_hosting.md`](../instructions/14_export_and_hosting.md) (sections 14.1–14.3).
> Do those first. **Skip** 14.4–14.5 (server, ports, LAN). A singleplayer game has no server.

## 15.1 What's different for singleplayer

| Multiplayer export | Singleplayer export |
|---|---|
| `Cambio.exe` + `Cambio.console.exe` + server `.bat` | just `Cambio.exe` (+ `Cambio.pck`) |
| players need your IP, the port open and the server running | double-click and play |
| `--server` command-line flag | not needed (remove it from `boot.gd`, Chapter 2) |
| `Net` autoload | removed |

Because there is no server, you can **embed the .pck** and ship a single file:
in the export preset, turn on `binary_format/embed_pck`. You get one `Cambio.exe` that you can send to anyone.

## 15.2 Keep tests out of the build

`export_filter="all_resources"` also packs `tests/*.gd`. It's harmless, but untidy. In the preset's **Resources** tab →
"Filters to exclude files/folders", enter:

```
tests/*
```

(The guide's `.md` files are never packed, because they aren't Godot resources.)

## 15.3 Export from the command line

```powershell
$g = "C:\Users\skye5\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
New-Item -ItemType Directory -Force ..\Cambio-Solo | Out-Null
& $g --headless --path . --export-release "CambioWindows" ..\Cambio-Solo\Cambio.exe
```

A Python habit worth keeping: put this in a `build.ps1` next to `project.godot`. Then run the tests first and export only if they pass:

```powershell
& $g --headless --path . --script res://tests/test_rules.gd; if ($LASTEXITCODE -ne 0) { exit 1 }
& $g --headless --path . --script res://tests/test_run.gd;   if ($LASTEXITCODE -ne 0) { exit 1 }
& $g --headless --path . --export-release "CambioWindows" ..\Cambio-Solo\Cambio.exe
```

(Both test scripts call `quit(1)` on failure, so `$LASTEXITCODE` works like a pytest exit code.)

## 15.4 Where the player's data lives

Everything the game writes goes to `user://`. In an exported game on Windows that is:

```
%APPDATA%\Godot\app_userdata\Cambio\
├── run.save        # the current run (Chapter 7) – deleted on game over
├── profile.cfg     # runs / victories / best stage (Chapter 7.8)
└── settings.cfg    # [cosmetics] character/hat (Chapter 13)
```

`Cambio` comes from `application/config/name` in `project.godot`. **If you rename the project, old saves "disappear"**, because the folder name changes.
To get a folder of your own instead of `Godot\app_userdata\…`, set **Project Settings → Application → Config →
Use Custom User Dir** and give it a name. Then the path becomes `%APPDATA%\<name>\`.

To start fresh while testing, delete that folder.

## 15.5 Before you share it: a short checklist

- [ ] Both test scripts print `RESULT: PASS`.
- [ ] Play one full stage in the exported `.exe`, not just in the editor. Some bugs only show up in exports, such as a file path with the wrong upper/lower case.
- [ ] Quit in the middle of a shop, restart, and check that CONTINUE RUN puts you back in the shop.
- [ ] Win or lose a run, and check that the stats in the menu have updated.
- [ ] Check that the window title and icon are what you want: **Project Settings → Application → Config → Name / Icon**.

## Check it works

1. Export with the command from 15.3.
2. Copy `Cambio.exe` (and `Cambio.pck` if it's not embedded) to another folder, or another PC, and double-click it.
3. Start a run, play a game and quit. Check that `%APPDATA%\Godot\app_userdata\Cambio\run.save` exists.
4. Start the exe again and check that CONTINUE RUN appears.

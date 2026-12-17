# Chapter 2 — Project Setup (singleplayer only)

Goal: an empty Godot project that boots into a menu, with the three autoloads the singleplayer game needs.
There is **no server and no `Net` autoload**.

> Adapted from [`../instructions/02_project_setup_and_boot.md`](../instructions/02_project_setup_and_boot.md).
> Skip that chapter's sections on `--server`, `--bot` and the `.bat` files.

## 2.1 Folder layout

```
cambio/
  project.godot
  icon.svg
  assets/cards/            "Clubs 1.png" ... "Spades 13.png", "Card Back 1.png"
  characters/              character scenes (Chapter 13)
  hats/                    hat scenes (Chapter 13)
  scenes/
    boot.tscn  menu.tscn  run.tscn  game.tscn
  scripts/
    boot.gd
    sfx.gd
    core/cambio_game.gd
    run/run.gd  run_data.gd  cambio_ai.gd  run_screen.gd
    game/game.gd  card_3d.gd  card.gdshader  table_room.gd  pixel_screen.gd
    ui/menu.gd  style.gd
    cosmetics/cosmetic_data.gd  character_figure.gd  cosmetics.gd
  tests/
    test_rules.gd  test_run.gd  calibrate_run.gd
```

**Why this split?** Each folder is one "layer". Lower layers never import higher ones:

```
core/        rules only            knows nothing about runs, AI or screens
run/         roguelite logic       uses core/
game/, ui/   screens               use run/ and core/
```

In Python you would make these separate packages so that `core` can be tested alone. Here it is the same idea.

Card images are named `"<Suit> <rank>.png"`, with rank 1 = Ace … 13 = King.
`Card3D` loads them by name (see the original Chapter 9).

## 2.2 `project.godot`

Only the important parts:

```ini
[application]
config/name="Cambio"
run/main_scene="res://scenes/boot.tscn"

[autoload]
Sfx="*res://scripts/sfx.gd"
Run="*res://scripts/run/run.gd"
Cosmetics="*res://scripts/cosmetics/cosmetics.gd"

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
```

The `*` in front of the path means "create a node from this script at startup".

| Autoload | Job | Chapter |
|---|---|---|
| `Sfx` | Plays synthesized sounds | 12 (original Chapter 12) |
| `Run` | The whole roguelite run | 7–10 |
| `Cosmetics` | The chosen character and hat | 13 |

> **Coming from the multiplayer project?**
> 1. Remove the `Net=` line.
> 2. Delete `scripts/net/` and `scripts/dev/bot.gd`.
> 3. Fix the three places that mention `Net`:
>    * `boot.gd`: replace the whole file with 2.3 below.
>    * `cosmetics.gd`: delete the line `Net.send_look(look)`.
>    * `game.gd`: see Chapter 12.2.
>    * `menu.gd`: see Chapter 13.1.

## 2.3 The boot scene

`scenes/boot.tscn` is one `Node` with `scripts/boot.gd` attached.
In the singleplayer build it only does two things:
1. It reads an optional `--screenshot` argument (handy for checking UI changes from a terminal).
2. It opens the menu.

```gdscript
extends Node
## Entry point. Opens the menu.
##   --screenshot=<file.png> [--shot_delay=4]   dev: capture the window once

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("screenshot"):
		_schedule_screenshot(args.screenshot, float(args.get("shot_delay", "4")))
	get_tree().change_scene_to_file.call_deferred(Run.MENU_SCENE)


func _schedule_screenshot(path: String, delay: float) -> void:
	var shot := Shot.new()
	shot.path = path
	shot.delay = delay
	get_tree().root.add_child.call_deferred(shot)


class Shot extends Node:          # an inner class, like a nested Python class
	var path := ""
	var delay := 4.0

	func _process(d: float) -> void:
		delay -= d
		if delay <= 0.0:
			get_viewport().get_texture().get_image().save_png(path)
			print("Saved screenshot to ", path)
			queue_free()
```

The args parsing is the GDScript version of this Python:

```python
args = {}
for a in sys.argv[1:]:
    if a.startswith("--"):
        k, _, v = a[2:].partition("=")
        args[k] = v
```

**Why `call_deferred`?** You can't change scenes while Godot is still in the middle of building the tree in `_ready`.
`call_deferred` means "run this at the end of the current frame". It is a bit like `loop.call_soon` in asyncio.

## 2.4 Empty scenes for the rest

Create each of these as a single root node with its script attached. The scripts come in later chapters.

| Scene | Root type | Script |
|---|---|---|
| `menu.tscn` | `Control` (Full Rect) | `scripts/ui/menu.gd` |
| `run.tscn` | `Control` (Full Rect) | `scripts/run/run_screen.gd` |
| `game.tscn` | `Control` (Full Rect) | `scripts/game/game.gd` |

`run.tscn` is literally this:

```ini
[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://scripts/run/run_screen.gd" id="1"]
[node name="RunScreen" type="Control"]
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
script = ExtResource("1")
```

## 2.5 A stub `Run` so the project boots

Before you write the real `Run` (Chapter 7), a 5-line stub keeps the project runnable:

```gdscript
# scripts/run/run.gd  (temporary)
extends Node
const MENU_SCENE := "res://scenes/menu.tscn"
const RUN_SCENE := "res://scenes/run.tscn"
const GAME_SCENE := "res://scenes/game.tscn"
```

## Check it works

1. Press F5. The window opens and switches to the (empty) menu scene without errors.
2. Check the Output panel. It must not mention `Net`.
3. From a terminal:

   ```powershell
   & $g --path . -- --screenshot=C:\temp\boot.png --shot_delay=2
   ```

   A PNG should appear after 2 seconds.

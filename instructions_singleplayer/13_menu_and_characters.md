# Chapter 13 — Menu and Characters

Matches files: `scripts/ui/menu.gd`, `scripts/cosmetics/cosmetic_data.gd`, `scripts/cosmetics/character_figure.gd`,
`scripts/cosmetics/cosmetics.gd`, `characters/robot.tscn`, `hats/top_hat.tscn`, `hats/party_hat.tscn`

> The general menu structure (`_build_ui`, one `_refresh()`, a settings `ConfigFile`, the toast) is explained in
> [`../instructions/06_menu_and_ui.md`](../instructions/06_menu_and_ui.md). This chapter shows only what a
> **singleplayer-only** menu needs, plus the character system.

## 13.1 A singleplayer-only menu

The project's `menu.gd` has panels for both modes. For singleplayer you keep three panels:

| Panel | Contents | Keep? |
|---|---|---|
| `mode_panel` | SINGLEPLAYER / MULTIPLAYER / CHARACTER / QUIT | keep it, but drop MULTIPLAYER |
| `solo_panel` | CONTINUE RUN, seed box, NEW RUN, profile stats | **keep** |
| `char_panel` | 3D preview, character slots, hat list | **keep** |
| `connect_panel`, `browser_panel`, `lobby_panel` | name/server, room list, lobby | **delete** |

Things to delete from `menu.gd`:
1. The variables for the deleted panels (`name_edit`, `addr_edit`, `room_list`, `lobby_*`, …).
2. In `_ready`, the four `Net.….connect(...)` lines and the `if Net.connected:` blocks.
3. In `_build_ui`, the "Connect", "Rooms" and "Lobby" sections.
4. Functions `_fill_lobby`, `_on_rooms_updated`, `_on_connection_changed`, and the name/server parts of `_load_settings`/`_save_settings`.

The new `_refresh` is short:

```gdscript
var mode := ""             # "" = choosing, "solo", "character"

func _refresh() -> void:
	mode_panel.visible = mode == ""
	solo_panel.visible = mode == "solo"
	char_panel.visible = mode == "character"
	if mode == "solo":
		_fill_solo()


func _set_mode(m: String) -> void:
	mode = m
	_refresh()
```

> **Even simpler:** skip `mode_panel` and show `solo_panel` right away, with a CHARACTER button inside it.
> Do whatever feels right. The panels don't depend on each other.

### The solo panel

```gdscript
	# Singleplayer
	v = _panel(col)
	solo_panel = v.get_parent()
	v.add_child(UiStyle.label("SINGLEPLAYER", 26))
	continue_btn = UiStyle.button("CONTINUE RUN", func(): Run.continue_run(), 22)
	v.add_child(continue_btn)
	v.add_child(UiStyle.label("SEED  (blank = random)", 14, UiStyle.DIM))
	seed_edit = LineEdit.new()
	seed_edit.max_length = 12
	seed_edit.placeholder_text = "random"
	seed_edit.text_submitted.connect(func(_t): _on_new_run())   # Enter = start
	v.add_child(seed_edit)
	v.add_child(UiStyle.button("NEW RUN", _on_new_run, 22))
	solo_stats = UiStyle.label("", 15, UiStyle.DIM)
	v.add_child(solo_stats)
	v.add_child(UiStyle.button("BACK", func(): _set_mode(""), 14))
```

```gdscript
func _fill_solo() -> void:
	continue_btn.visible = Run.has_save()          # only if there's something to continue
	var p := Run.profile()
	if p.runs == 0:
		solo_stats.text = "No runs yet. Good luck."
	else:
		solo_stats.text = "Runs %d   Victories %d   Best stage %d" % [p.runs, p.victories, p.best_stage]


func _on_new_run() -> void:
	if Run.has_save():
		Run.delete_save()                           # one run at a time
	Run.new_run(seed_edit.text)
```

In `_ready`, connect `Run.error_message.connect(show_toast)` so that "The saved run could not be loaded." shows up.

## 13.2 The character system in three layers

```mermaid
flowchart LR
  D[CosmeticData<br/>registry: what exists] --> F[CharacterFigure<br/>builds the 3D node]
  D --> C[Cosmetics autoload<br/>what YOU picked, saved]
  C --> M[menu preview]
  F --> M
  F --> T[table figures]
```

| Layer | File | Python analogy |
|---|---|---|
| **Registry** | `cosmetic_data.gd`, `class_name CosmeticData` | a `catalog.py` with constants and lookup functions |
| **Builder** | `character_figure.gd`, `class_name CharacterFigure` | a factory function `build(look) -> Node` |
| **Selection** | `cosmetics.gd`, autoload `Cosmetics` | a settings singleton that saves to disk |

A **look** is a tiny dict: `{"character": "robot", "hat": "party_hat"}`. `""` means the default shadow figure, or no hat.

## 13.3 The registry: adding content is just data

```gdscript
const CHARACTER_SLOTS := 4                 # the menu shows 4 slots; empty ones say "???"
const DEFAULT_CHARACTER := ""
const NO_HAT := ""

const CHARACTERS: Array[Dictionary] = [
	{"id": "robot", "name": "Robot", "desc": "Placeholder character. Beep boop, low scores only.", "scene": "res://characters/robot.tscn"},
]

const HATS := {
	"top_hat": {"name": "Top Hat", "desc": "Placeholder hat.", "scene": "res://hats/top_hat.tscn"},
	"party_hat": {"name": "Party Hat", "desc": "Placeholder hat.", "scene": "res://hats/party_hat.tscn",
		"rotation": Vector3(0, 0, 0.25), "offset": Vector3(0.03, 0, 0)},     # tilted, a bit to the side
}
```

Optional keys: a character can have `hat_offset`/`hat_scale` (which apply to all hats on it).
A hat can have `offset`, `rotation`, `scale`, and `only_for: ["robot"]` to fit only some characters.

The **safety net** is `sanitize(look)`. It turns any look, including one with deleted ids from an old settings file, into a valid look:

```gdscript
static func sanitize(look: Variant) -> Dictionary:
	var l := clean(look)
	var out := {"character": DEFAULT_CHARACTER, "hat": NO_HAT}
	if not character(l.character).is_empty():
		out.character = l.character
	if hat_fits(l.hat, out.character):
		out.hat = l.hat
	return out
```

In singleplayer you can ignore `clean()`. It exists for the multiplayer server.

## 13.4 Building a figure

```gdscript
static func build(look: Dictionary) -> Dictionary:
	look = CosmeticData.sanitize(look)
	var def := CosmeticData.character(look.character)
	var fig: Dictionary
	var path: String = def.get("scene", "")
	if path != "" and ResourceLoader.exists(path):
		fig = _from_scene(load(path).instantiate())    # your .tscn
	else:
		fig = _default_figure()                         # built in code: the shadow
	fig.head_rest = fig.head.position
	if look.hat != CosmeticData.NO_HAT:
		attach_hat(fig.anchor, look.hat, def)
	fig.erase("anchor")
	return fig                                          # {root, head, head_rest, eye_mat}
```

`_from_scene` looks up nodes **by name** in your scene:

| Node in your .tscn | Used for | Required? |
|---|---|---|
| `Head` (Node3D) | idle bobbing and turning | no (the root is used) |
| `HatAnchor` (Node3D, child of Head) | where hats attach | no (one is added automatically) |
| meshes in group `eyes` | glow red when it's that seat's turn | no |

`attach_hat` instantiates the hat scene under the anchor and applies the offset, rotation and scale from the registry.

## 13.5 The `Cosmetics` autoload without `Net`

The only change for singleplayer is to delete the line `Net.send_look(look)` (Chapter 2):

```gdscript
extends Node
## `Cosmetics` autoload: the player's chosen character and hat, saved in settings.cfg.

signal changed

const SETTINGS_PATH := "user://settings.cfg"

var look := {"character": CosmeticData.DEFAULT_CHARACTER, "hat": CosmeticData.NO_HAT}


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	look = CosmeticData.sanitize({
		"character": cfg.get_value("cosmetics", "character", ""),
		"hat": cfg.get_value("cosmetics", "hat", ""),
	})


func set_character(id: String) -> void:
	_apply({"character": id, "hat": look.hat})       # the hat may be dropped if it doesn't fit


func set_hat(id: String) -> void:
	_apply({"character": look.character, "hat": id})


func _apply(new_look: Dictionary) -> void:
	new_look = CosmeticData.sanitize(new_look)
	if new_look == look:
		return
	look = new_look
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("cosmetics", "character", look.character)
	cfg.set_value("cosmetics", "hat", look.hat)
	cfg.save(SETTINGS_PATH)
	changed.emit()                                   # the menu preview redraws
```

## 13.6 The menu panel

`_build_character_panel` creates a small **separate 3D world** for the preview: a `SubViewportContainer`, then a
`SubViewport` with `own_world_3d = true`, a camera, two lights and an empty `char_pivot` node.
`_process` rocks `char_pivot.rotation.y` back and forth.

`_fill_character()` rebuilds everything from `Cosmetics.look`, the same "rebuild on change" pattern as the hub:

```gdscript
func _fill_character() -> void:
	var look: Dictionary = Cosmetics.look
	for c in char_pivot.get_children():
		c.queue_free()
	char_pivot.add_child(CharacterFigure.build(look).root)       # preview
	...
	for i in CosmeticData.CHARACTER_SLOTS:                        # 4 slots, filled or "???"
		if i < CosmeticData.CHARACTERS.size():
			var cd: Dictionary = CosmeticData.CHARACTERS[i]
			var id: String = cd.id
			b = UiStyle.button(_mark(str(cd.name).to_upper(), look.character == id), func(): Cosmetics.set_character(id), 14)
		...
	for id in CosmeticData.HATS:                                  # only hats that fit
		if not CosmeticData.hat_fits(id, look.character):
			continue
		...
```

It is connected once with `Cosmetics.changed.connect(_fill_character)`.

## 13.7 Where does the look show up in singleplayer?

The table draws figures only for **other** seats, because you sit in first person. In singleplayer your character is
therefore shown in the menu preview. To make the cosmetics matter more, you can give the **AIs** looks.
This is a small addition to `Run._build_view` (Chapter 8.4):

```gdscript
const AI_LOOKS := [{"character": "robot", "hat": "top_hat"}, {"character": "", "hat": "party_hat"}]

func _build_view() -> Dictionary:
	var v := game.view_for(PLAYER)
	...
	for i in v.seats.size():
		if i != PLAYER:
			v.seats[i]["look"] = AI_LOOKS[i % AI_LOOKS.size()]     # game.gd reads seats[i].look
	return v
```

`game.gd` already does `CharacterFigure.build(CosmeticData.sanitize(view.seats[s].get("look", {})))`, so nothing else changes.
A nice idea is to put a `"look"` key on each boss in `scripts/content/bosses.gd` and use it for the boss seat.

## 13.8 Adding your own character or hat

**Character:**
1. In Godot: **Scene → New Scene → 3D Scene**. Name the root after the character.
2. Build it from `MeshInstance3D`s. It should be about 1.2 m tall, facing **−Z**, with the origin at the body's centre (like `robot.tscn`).
3. Add a `Node3D` named **`Head`** and put the head meshes inside it. Add a `Node3D` **`HatAnchor`** on top of the head.
4. Select the eye meshes → **Node** tab → **Groups** → add `eyes`.
5. Save as `res://characters/<id>.tscn` and add a row to `CosmeticData.CHARACTERS`.

**Hat:** a scene with the origin **at the hat's base** and facing −Z (see `party_hat.tscn`: the cone's centre is at y = 0.13
and its height is 0.26). Save it as `res://hats/<id>.tscn` and add an entry to `CosmeticData.HATS`.
If it sits wrong, adjust its `offset`, `rotation` or `scale` in the registry rather than in the scene.

## Check it works

1. Run the project → CHARACTER: there are 4 slots: **SHADOW**, **ROBOT**, `???`, `???`.
2. Pick ROBOT and then PARTY HAT. The preview shows a robot with a tilted yellow cone.
3. Restart the game: the choice is still there (`user://settings.cfg`, section `[cosmetics]`).
4. SINGLEPLAYER: NEW RUN with seed `TEST` → the hub opens. Back in the menu, CONTINUE RUN is visible.
5. The debugger shows no `Net` errors.

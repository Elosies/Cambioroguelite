# Chapter 11 — The Hub Screen (`run_screen.gd`)

Matches files: `scripts/run/run_screen.gd`, `scenes/run.tscn`

Between games you are on the **hub**: phase intros, results, shops, the deck viewer, victory and game over.
It is **one scene** that redraws itself from `Run.s`.

> UI basics (Containers, `UiStyle.label()/button()/theme()`, toasts with a Tween) are explained in
> [`../instructions/06_menu_and_ui.md`](../instructions/06_menu_and_ui.md) (sections 6.1, 6.2 and 6.7).
> The 3D background (`PixelScreen`, `TableRoom`) comes from
> [`../instructions/07_3d_room_and_lighting.md`](../instructions/07_3d_room_and_lighting.md) and
> [`08_pixel_screen_post_effect.md`](../instructions/08_pixel_screen_post_effect.md).

## 11.1 The idea: an immediate-mode-style UI

Instead of keeping many widgets in sync with the data, the hub **deletes and rebuilds its content every time `Run` changes**.
It works like a React render function, or a Python function that prints the whole screen again:

```python
def refresh():
    clear(main)
    if s["screen"] == "shop": show_shop()
    elif s["screen"] == "result": show_result()
    ...
run.on_changed(refresh)
```

There are only a few dozen widgets, so this is instant. **It can never show stale data.**

## 11.2 The scene is almost empty

`scenes/run.tscn` contains only a root `Control` with `run_screen.gd` attached. Everything else is created in code,
so there are no node paths that can break:

```gdscript
extends Control

var screen: PixelScreen
var camera: Camera3D
var header: Label             # "STAGE 2/8  ♥♥  $12  seed K7PX2M"
var track: HBoxContainer      # QUALIFIER > [TOURNEY] > BOSS > MARKET
var main: VBoxContainer       # the page content (rebuilt every refresh)
var slots_box: VBoxContainer  # your 5 charm/item slots
var boss_box: VBoxContainer   # this stage's boss and cheats
var deck_overlay: PanelContainer
var deck_grid: GridContainer
var toast: Label

var deck_mode := "view"       # view | remove | spell
var pending_spell := -1       # offer index waiting for a target card


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	screen = PixelScreen.new()               # 3D background, slowly orbiting camera
	add_child(screen)
	var world := Node3D.new()
	screen.viewport.add_child(world)
	world.add_child(TableRoom.new())
	camera = Camera3D.new()
	camera.fov = 55.0
	world.add_child(camera)
	_build_ui()
	Run.changed.connect(_refresh)            # <- the whole wiring
	Run.error_message.connect(show_toast)
	Sfx.ambience(true)
	if not Run.active:                       # opened directly in the editor? go to the menu
		get_tree().change_scene_to_file.call_deferred(Run.MENU_SCENE)
		return
	_refresh()
```

## 11.3 Layout

```
+--------------------------------------------------------------+
| header                             track: QUAL > TOURNEY ... |
+---------------------------------------+----------------------+
| main (scrollable)                     | slots_box            |
|   page title                          |   charm (SELL $3)    |
|   page content                        | boss_box             |
|   buttons                             | [DECK] [SAVE & MENU] |
+---------------------------------------+----------------------+
             deck_overlay (hidden, centred)        toast
```

`_build_ui()` builds this with `MarginContainer` → `VBoxContainer` → `HBoxContainer` …,
the same way you would nest `tk.Frame`s with `pack()`.
A small helper avoids repeating the panel code:

```gdscript
func _panel(parent: Control, min_w: float = 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 0)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	return v                                  # add your content to the returned box
```

## 11.4 `_refresh()`: one switch on `s.screen`

```gdscript
func _refresh() -> void:
	if not is_inside_tree() or Run.s.is_empty():
		return
	var s: Dictionary = Run.s
	var lives := "♥".repeat(maxi(0, s.lives)) if s.lives <= 6 else "♥ x%d" % s.lives
	header.text = "STAGE %d%s   %s   $%d   seed %s" % [s.stage, ..., lives, s.gold, s.seed_text]
	_fill_track()
	_fill_slots()
	_fill_boss()
	for c in main.get_children():
		c.queue_free()                        # delete last page
	match s.screen:                           # draw the new one
		"result":
			_show_result()
		"shop", "market":
			_show_shop()
		"victory":
			_show_victory()
		"gameover":
			_show_gameover()
		_:
			_show_intro()
	if deck_overlay.visible:
		_fill_deck()
```

`queue_free()` deletes a node at the end of the frame, like `widget.destroy()`.

**Adding a new page** (e.g. a "treasure room" event): set `Run.s.screen = "treasure"` somewhere in `Run`,
add `"treasure": _show_treasure()` here and write `_show_treasure()`. Nothing else changes.

## 11.5 A page: buttons call `Run`, nothing else

```gdscript
func _show_intro() -> void:
	var s: Dictionary = Run.s
	var pname := Run.phase_name()
	_title("%s" % RunData.PHASE_TITLES[pname])
	if s.attempt > 0:
		_text("Retry #%d" % s.attempt, 16, UiStyle.ACCENT)
	var v := _panel(main)
	var d := UiStyle.label(Run.phase_description(), 18)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	v.add_child(UiStyle.label("Turns per game: %d" % Run._player_mods().turn_limit, 16, UiStyle.DIM))
	...
	var b := UiStyle.button("PLAY", func(): Run.start_game(), 26)
	main.add_child(b)
	b.grab_focus.call_deferred()              # Enter / gamepad A presses PLAY
```

The UI **never changes `Run.s` itself**. It calls a `Run` method, which changes the state, saves and emits `changed`.
That signal triggers `_refresh`. The data flows in one direction:

```mermaid
flowchart LR
  B[Button click] --> R[Run.buy / start_game / leave_shop ...]
  R --> S[(Run.s)]
  R -->|changed| F[_refresh]
  F -->|reads| S
```

## 11.6 The shop page and offer boxes

```gdscript
func _show_shop() -> void:
	var s: Dictionary = Run.s
	var market: bool = s.screen == "market"
	_title("BLACK MARKET" if market else "SHOP", Color(0.75, 0.45, 1.0) if market else UiStyle.ACCENT)
	...
	var grid := GridContainer.new()
	grid.columns = 3
	main.add_child(grid)
	for i in s.shop.offers.size():
		grid.add_child(_offer_box(i, s.shop.offers[i]))
	var row := HBoxContainer.new()
	main.add_child(row)
	row.add_child(UiStyle.button("REROLL $%d" % Run.reroll_cost(), func(): _err(Run.reroll()), 16))
	var rm := UiStyle.button("REMOVE A CARD $%d" % Run.removal_cost(), func(): _open_deck("remove"), 16)
	rm.disabled = s.deck.size() <= RunData.MIN_DECK
	row.add_child(rm)
	var next := "NEXT STAGE" if market else (...)
	row.add_child(UiStyle.button(next, func(): Run.leave_shop(), 18))
```

`_offer_box(i, offer)` is a small "component": a `PanelContainer` with title, kind, description and a BUY button.
It does a `match` on `offer.type` (`item` / `spell` / `card`) to pick the text and colour.

**Lambdas capturing a loop variable.** In the slot list you'll see:

```gdscript
for i in RunData.MAX_SLOTS:
	...
	var idx := i
	row.add_child(UiStyle.button("SELL $%d" % Run.sell_value(i), func(): _err(Run.sell(idx)), 13))
```

GDScript lambdas capture **values** at creation time, so even `i` would work. The `var idx := i` copy makes the intent clear.
(In Python you need the `lambda idx=i:` trick for this.)

## 11.7 Errors become toasts

```gdscript
func _err(e: String) -> bool:     # returns true on success, so it can be used in `if`
	if e != "":
		show_toast(e)
		return false
	return true
```

This is the receiving end of the "return an error string" convention from Chapter 8.6.

## 11.8 The deck overlay: one grid, three modes

| `deck_mode` | Opened by | Click does |
|---|---|---|
| `view` | DECK button | nothing (buttons disabled) |
| `remove` | REMOVE A CARD | `Run.remove_card(index)` |
| `spell` | BUY on a spell offer | `Run.buy(pending_spell, index)` |

```gdscript
func _buy(i: int) -> void:
	var o: Dictionary = Run.s.shop.offers[i]
	if o.type == "spell":
		pending_spell = i            # remember which offer...
		_open_deck("spell")          # ...and ask which card
		return
	_err(Run.buy(i))


func _deck_click(index: int) -> void:
	match deck_mode:
		"remove":
			if _err(Run.remove_card(index)):
				_close_deck()
		"spell":
			if _err(Run.buy(pending_spell, index)):
				_close_deck()
```

`_fill_deck()` sorts by rank and suit with `sort_custom` (≈ `sorted(key=...)`, except that it takes a "less than" function).
It keeps the **original deck index** so that clicks remove the right card:

```gdscript
var order: Array = range(deck.size())
order.sort_custom(func(a, b):
	var ca: Dictionary = deck[a]
	var cb: Dictionary = deck[b]
	return ca.rank < cb.rank if ca.rank != cb.rank else ca.suit < cb.suit)
for idx in order:
	...
	var i: int = idx
	b.pressed.connect(func(): _deck_click(i))
```

## 11.9 Victory and game over

* `_show_victory()`: **ENDLESS MODE** → `Run.choose_endless()`, **END RUN** → `Run.end_run()`.
* `_show_gameover()`: **NEW RUN** → `Run.new_run()`, **MENU** → `Run.abandon_run()`.
* `_stats_panel()` shows `Run.s.stats` in a 4-column `GridContainer`.

## Check it works

1. Start a new run: the intro page shows **QUALIFIER**, the limit and a PLAY button. The track highlights `[QUALIFIER]`.
2. Clear a phase: the result page shows `+$N`, and **TO THE SHOP** shows 4 offers and the interest line.
3. Buy a charm. It appears in the slots with a SELL button and your gold goes down.
4. Click **DECK**: 52 cards sorted A♣ … K♠. In the market, buy a spell, click a card,
   and that card is coloured with a `*` in the deck.
5. **SAVE & MENU**, then CONTINUE RUN: you return to the same shop with the same offers.

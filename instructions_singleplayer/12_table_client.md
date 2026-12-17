# Chapter 12 — The Table Client (`game.gd`) for Singleplayer

Matches files: `scripts/game/game.gd`, `scripts/game/card_3d.gd`, `scripts/game/table_room.gd`,
`scripts/game/card.gdshader`, `scripts/sfx.gd`

The 3D table is **the biggest part of the project, and it is almost identical to multiplayer**.
Build it by following the original course, then make the small changes in 12.2–12.5.

## 12.1 Reuse these chapters as-is

| Topic | Original chapter | Notes for singleplayer |
|---|---|---|
| Room, lights, table | [07_3d_room_and_lighting](../instructions/07_3d_room_and_lighting.md) | unchanged. The hub (Ch. 11) reuses `TableRoom` too. |
| Pixel look | [08_pixel_screen_post_effect](../instructions/08_pixel_screen_post_effect.md) | **removed**: skip it. Add the 3D world directly as a child of the screen instead of under `PixelScreen.viewport`. |
| 3D card | [09_the_3d_card](../instructions/09_the_3d_card.md) | plus `set_face(rank, suit, spell)` showing a spell label (12.5) |
| Card shader | [10_card_shader](../instructions/10_card_shader.md) | unchanged |
| Table client | [11_game_table_client](../instructions/11_game_table_client.md) | **read it, then apply 12.2–12.5** |
| Sound | [12_sound_synthesis](../instructions/12_sound_synthesis.md) | unchanged (`Sfx` autoload) |

Why does the table barely change? Because of the design in Chapter 8: the table only talks to a **source**
(`view`, `take_events`, `send_action`, `game_updated`, `error_message`). Online, the source is `Net`.
In singleplayer, it's `Run`. The table only renders the `view` dict, so it doesn't care where the game runs.

> In Python terms, `game.gd` is a view that depends on an interface, and you inject a different implementation.

## 12.2 Point the table at `Run`

The multiplayer project chooses the source at runtime (`game.gd` lines 39–40 and 88–89):

```gdscript
var src: Node              # Net (online) or Run (singleplayer); same interface
var solo := false
...
	solo = Run.in_game
	src = Run if solo else Net
```

In a **singleplayer-only** build there is no `Net` autoload. Replace those lines with:

```gdscript
var src: Node = Run        # the only source
var solo := true
```

and remove the line `src = Run if solo else Net` in `_ready`. The rest of `_ready` stays the same:

```gdscript
	src.game_updated.connect(_on_update)
	src.error_message.connect(show_toast)
	if not src.view.is_empty():    # Run already built the view in start_game()
		_on_update()
```

Now find and fix every other `Net.` reference in `game.gd`:

| Where | Multiplayer | Singleplayer |
|---|---|---|
| `_leave()` (~line 839) | `if solo: Run.quit_to_menu() else: Net.leave_room()` | just `Run.quit_to_menu()` |
| `_fill_end_panel()` (~943–947) | DEAL AGAIN / LOBBY / LEAVE buttons | delete; keep only the `if solo:` part (12.4) |
| `leave_btn` text (~739) | `"SAVE & QUIT" if solo else "LEAVE TABLE"` | `"SAVE & QUIT"` |

**Tip:** after the edit, search the file for `Net` (Ctrl+F in the script editor). The editor would also show
"Identifier 'Net' not declared" errors for any you missed.

You may keep the `solo` checks (`if solo:`) as they are, because `solo` is always true. Removing them is a nice cleanup
once everything works.

## 12.3 The HUD: turns left, totals, run panel

**Turns left.** `view_for` sends `turns_left` per seat (Chapter 3), and `_update_hud` shows it:

```gdscript
	var tl: int = my.get("turns_left", -1)
	if tl >= 0 and view.phase != G.Phase.ENDED:
		players_box.add_child(UiStyle.label("TURNS LEFT %d" % tl, 18,
			Color(1, 0.45, 0.35) if tl <= 2 else UiStyle.ACCENT))     # red when it's getting tight
```

**Per-seat totals.** `Run._build_view` put `seat.total` (qualifier total or boss wins) and `run.total_label` in the view:

```gdscript
	var total_label: String = _run().get("total_label", "total") if solo else "total"
	...
		if total_label != "":
			text += "  %s %d" % [total_label, seat.get("total", 0)]


func _run() -> Dictionary:          # small accessor for view.run
	return view.get("run", {})
```

**Run panel.** A box on the right shows the stage, lives, gold, progress and charms, plus one **USE** button per consumable item:

```gdscript
func _update_run_panel() -> void:
	for c in run_rows.get_children():
		c.queue_free()                            # rebuild-on-change, like the hub (Ch. 11)
	var r := _run()
	if r.is_empty():
		return
	run_rows.add_child(UiStyle.label("STAGE %d  -  %s" % [r.stage, str(r.phase).to_upper()], 18, UiStyle.ACCENT))
	run_rows.add_child(UiStyle.label("LIVES %s   GOLD %d" % ["♥".repeat(maxi(0, r.lives)), r.gold], 16))
	run_rows.add_child(UiStyle.label(r.progress, 14, UiStyle.DIM))
	if not r.charms.is_empty():
		run_rows.add_child(UiStyle.label("CHARMS: " + ", ".join(r.charms), 14, Color(0.7, 0.8, 1.0)))
	var playing: bool = view.phase != G.Phase.ENDED
	for it in r.items:
		var idx: int = it.index
		var b := UiStyle.button("USE " + str(it.name).to_upper(), func(): _use_item(idx), 14)
		b.tooltip_text = it.desc
		b.disabled = not playing
		run_rows.add_child(b)


func _use_item(index: int) -> void:
	var err := Run.use_item(index)
	if err != "":
		show_toast(err)
	else:
		Sfx.play("flip")
```

`run_panel` is created in `_build_hud` next to the other HUD panels, with `run_panel.visible = solo`.

## 12.4 Click meaning: free peeks

Items like the Peek Potion give a **free peek** (Chapter 3.7). The next click on a matching card should *peek* instead of its normal meaning.
This check comes **first** in `_card_action` (the "what would clicking this card do?" function from orig 11.7):

```gdscript
	if view.phase != G.Phase.ENDED and not reveals.has(id):
		var fp: Dictionary = view.get("free_peeks", {})      # {"own": n, "other": n}
		var own_peek: bool = view.phase == G.Phase.PEEK and owner == me and view.seats[me].peeks_left > 0
		if not own_peek and fp.get("own" if owner == me else "other", 0) > 0:
			return "free_peek"
	match view.phase:
		...                                                   # the normal rules, unchanged
```

`_on_card_clicked` sends whatever `_card_action` returns, so `src.send_action("free_peek", id)` reaches `CambioGame.apply`.
Add a highlight colour for it to the `HOVER_COLORS` table at the top of the file:

```gdscript
	"free_peek": Color(0.4, 0.9, 0.8),
```

## 12.5 The end-of-game panel

In singleplayer the end panel shows **the run's summary** (`s.last_game` from Chapter 9) and one button:

```gdscript
	if solo:
		var sm: Dictionary = _run().get("summary", {})
		if not sm.is_empty():
			end_title.text = str(sm.get("title", "ROUND OVER"))
			end_title.add_theme_color_override("font_color", UiStyle.GOOD if sm.get("passed", true) else Color(1, 0.4, 0.3))
			for line in sm.get("lines", []):
				var l := UiStyle.label(str(line), 15, UiStyle.TEXT)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = 400
				end_rows.add_child(l)
		end_buttons.add_child(UiStyle.button("CONTINUE", func(): Run.continue_after_game()))
		return
```

`continue_after_game` either deals the next game of the phase or returns to the hub (Chapter 8.7).

### Small singleplayer touches (optional)

* **New events.** `_handle_event` reacts to `"cheat_swap"` (purple eye flash and a "SWAPPED ONE OF YOUR CARDS!" banner)
  and `"anchored"` (a thud and a banner). Both are produced by the engine hooks in Chapter 3.
* **Boss figure.** In `_build_figure`, `if solo and s == _run().get("boss_seat", -1):` makes the boss 1.25× bigger
  with red eyes and a purple back light.
* **Hint text.** With one seat (`n == 1`), the hint explains that Cambio ends a solo game at once.
* **Spell label.** `reveal` events carry `"spell"`, and `revealed_faces[id] = [rank, suit, spell]` is stored for each card.
  `Card3D.set_face(rank, suit, spell)` (card_3d.gd ~line 106) then adds a small coloured `Label3D` with the spell name
  on the card face. The name and colour come from `const SPELL_INFO := RunData.SPELLS` at the top of card_3d.gd.

## Check it works

1. Run the project. If anything still references `Net`, the debugger lists the error at startup.
2. NEW RUN → PLAY: a solo table with **TURNS LEFT 8** and the run panel on the right.
3. Call Cambio (the bell) on your first turn. The game ends at once and the end panel shows **GAME 1: N POINTS**
   with the qualifier total. CONTINUE deals game 2.
4. With a Peek Potion: USE → your cards highlight teal → click one → it flips.
5. **SAVE & QUIT** returns to the menu. CONTINUE RUN restarts the same game (same deal).

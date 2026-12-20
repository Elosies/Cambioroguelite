extends Control
## Singleplayer run hub: phase intros, results, shops, black market, deck and
## charm management, victory and game over screens.

var camera: Camera3D
var _t := 0.0

var header: Label
var track: HBoxContainer
var main: VBoxContainer
var slots_box: VBoxContainer
var boss_box: VBoxContainer
var _stage_effects_box: VBoxContainer
var deck_btn: Button
var deck_overlay: PanelContainer
var deck_title: Label
var deck_grid: GridContainer
var toast: Label
var _toast_tween: Tween

var deck_mode := "view"      # view | remove | spell
var pending_spell := -1      # offer index waiting for a target card


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var world := Node3D.new()
	add_child(world)
	world.add_child(TableRoom.new())
	camera = Camera3D.new()
	camera.fov = 55.0
	world.add_child(camera)
	_place_camera()
	_build_ui()
	Run.changed.connect(_refresh)
	Run.error_message.connect(show_toast)
	Sfx.ambience(true)
	if not Run.active:
		get_tree().change_scene_to_file.call_deferred(Run.MENU_SCENE)
		return
	_refresh()


func _process(delta: float) -> void:
	_t += delta
	_place_camera()


func _place_camera() -> void:
	var a := _t * 0.05 + 2.4
	var pos := Vector3(sin(a) * 1.5, 1.1 + sin(_t * 0.3) * 0.05, cos(a) * 1.5)
	camera.look_at_from_position(pos, Vector3(0, 0.1, 0))


# =========================================================================
# Layout
# =========================================================================

func _panel(parent: Control, min_w: float = 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 0)
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	return v


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	outer.add_child(top)
	header = UiStyle.label("", 22)
	top.add_child(header)
	track = HBoxContainer.new()
	track.add_theme_constant_override("separation", 6)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(track)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	body.add_child(scroll)
	main = VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 12)
	scroll.add_child(main)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(360, 0)
	side.add_theme_constant_override("separation", 12)
	body.add_child(side)
	slots_box = _panel(side)
	_stage_effects_box = _panel(side)
	boss_box = _panel(side)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	side.add_child(row)
	deck_btn = UiStyle.button("DECK", func(): _open_deck("view"), 16)
	row.add_child(deck_btn)
	row.add_child(UiStyle.button("SAVE & MENU", func(): Run.quit_to_menu(), 16))

	# Deck viewer overlay
	deck_overlay = PanelContainer.new()
	deck_overlay.set_anchors_preset(Control.PRESET_CENTER)
	deck_overlay.custom_minimum_size = Vector2(900, 560)
	deck_overlay.position = Vector2(-450, -280)
	deck_overlay.visible = false
	add_child(deck_overlay)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	deck_overlay.add_child(dv)
	deck_title = UiStyle.label("", 20)
	deck_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(deck_title)
	var ds := ScrollContainer.new()
	ds.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ds.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(ds)
	deck_grid = GridContainer.new()
	deck_grid.columns = 9
	deck_grid.add_theme_constant_override("h_separation", 6)
	deck_grid.add_theme_constant_override("v_separation", 6)
	ds.add_child(deck_grid)
	dv.add_child(UiStyle.button("CLOSE", _close_deck, 16))

	toast = UiStyle.label("", 20, Color(1, 0.4, 0.3))
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position = Vector2(-400, -60)
	toast.size = Vector2(800, 40)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast)


# =========================================================================
# Refresh
# =========================================================================

func _refresh() -> void:
	if not is_inside_tree() or Run.s.is_empty():
		return
	var s: Dictionary = Run.s
	var lives := "♥".repeat(maxi(0, s.lives)) if s.lives <= 6 else "♥ x%d" % s.lives
	header.text = "STAGE %d%s   %s   $%d   seed %s" % [s.stage, "  (endless)" if s.stage > RunData.FINAL_STAGE else "/%d" % RunData.FINAL_STAGE, lives, s.gold, s.seed_text]
	_fill_track()
	_fill_slots()
	_fill_boss()
	_fill_stage_effects()
	for c in main.get_children():
		c.queue_free()
	match s.screen:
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


func _fill_track() -> void:
	for c in track.get_children():
		c.queue_free()
	var s: Dictionary = Run.s
	var steps: Array = []
	for i in RunData.PHASES.size():
		steps.append([RunData.PHASE_TITLES[RunData.PHASES[i]], i])
	for i in steps.size():
		var done: bool = steps[i][1] < s.phase or (steps[i][1] == s.phase and s.screen in ["shop", "market"])
		var cur: bool = steps[i][1] == s.phase and not done
		var col := UiStyle.GOOD if done else (UiStyle.ACCENT if cur else UiStyle.DIM)
		track.add_child(UiStyle.label(("[%s]" if cur else "%s") % steps[i][0], 16, col))
		track.add_child(UiStyle.label(">", 16, UiStyle.DIM))
	var mk: bool = s.screen == "market" or (s.phase == 2 and s.screen == "shop")
	track.add_child(UiStyle.label("MARKET", 16, UiStyle.ACCENT if s.screen == "market" else (UiStyle.DIM if not mk else UiStyle.TEXT)))


func _fill_slots() -> void:
	for c in slots_box.get_children():
		c.queue_free()
	var s: Dictionary = Run.s
	slots_box.add_child(UiStyle.label("CHARMS & ITEMS  %d/%d" % [s.slots.size(), RunData.MAX_SLOTS], 15, UiStyle.DIM))
	var can_sell: bool = s.screen in ["shop", "market"]
	for i in RunData.MAX_SLOTS:
		if i >= s.slots.size():
			slots_box.add_child(UiStyle.label("  - empty -", 15, Color(0.35, 0.33, 0.3)))
			continue
		var d: Dictionary = Content.def(s.slots[i])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		slots_box.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		row.add_child(info)
		info.add_child(UiStyle.label("%s  (%s)" % [d.name, d.kind], 16, RunData.RARITY_COLORS[d.rarity]))
		var dl := UiStyle.label(d.desc, 12, UiStyle.DIM)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(240, 0)
		info.add_child(dl)
		if not d.tags.is_empty():
			info.add_child(UiStyle.label(Content.tags_text(d.id), 11, Color(0.5, 0.6, 0.7)))
		if can_sell:
			var idx := i
			row.add_child(UiStyle.button("SELL $%d" % Run.sell_value(i), func(): _err(Run.sell(idx)), 13))


func _fill_stage_effects() -> void:
	for c in _stage_effects_box.get_children():
		c.queue_free()
	var ids: Array = Run.s.get("stage_mods", [])
	_stage_effects_box.get_parent().visible = not ids.is_empty()
	if ids.is_empty():
		return
	_stage_effects_box.add_child(UiStyle.label("STAGE EFFECT", 15, UiStyle.DIM))
	for id: String in ids:
		var d: Dictionary = Content.def(id)
		var l := UiStyle.label("• %s: %s" % [d.name, d.desc], 13, UiStyle.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(300, 0)
		_stage_effects_box.add_child(l)


func _fill_boss() -> void:
	for c in boss_box.get_children():
		c.queue_free()
	var b: Dictionary = Run.s.boss
	boss_box.add_child(UiStyle.label("THIS STAGE'S BOSS", 15, UiStyle.DIM))
	boss_box.add_child(UiStyle.label(b.name, 22, UiStyle.ACCENT))
	for c in b.cheats:
		var d: Dictionary = Content.def(c)
		var l := UiStyle.label("• %s: %s" % [d.name, d.desc], 13, UiStyle.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(300, 0)
		boss_box.add_child(l)


# =========================================================================
# Screens
# =========================================================================

func _title(text: String, color: Color = UiStyle.ACCENT) -> void:
	main.add_child(UiStyle.label(text, 44, color))


func _text(text: String, size: int = 18, color: Color = UiStyle.TEXT) -> Label:
	var l := UiStyle.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	main.add_child(l)
	return l


func _show_intro() -> void:
	var s: Dictionary = Run.s
	var pname := Run.phase_name()
	_title("%s" % RunData.PHASE_TITLES[pname])
	if s.attempt > 0:
		_text("Retry #%d" % s.attempt, 16, UiStyle.ACCENT)
	var v := _panel(main)
	var d := UiStyle.label(Run.phase_description(), 18)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(600, 0)
	v.add_child(d)
	v.add_child(UiStyle.label("Turns per game: %d" % Run._player_mods().turn_limit, 16, UiStyle.DIM))
	if pname == "tourney":
		var names: Array = []
		for f in s.progress.field:
			names.append("%s (%s)" % [f.name, RunData.PERSONALITIES[f.personality].name])
		v.add_child(UiStyle.label("Opponents: " + ", ".join(names), 16, UiStyle.DIM))
	if pname == "boss":
		v.add_child(UiStyle.label("Opponent: %s" % s.boss.name, 16, UiStyle.ACCENT))
	v.add_child(UiStyle.label("Your deck: %d cards" % s.deck.size(), 16, UiStyle.DIM))
	var b := UiStyle.button("PLAY", func(): Run.start_game(), 26)
	main.add_child(b)
	b.grab_focus.call_deferred()


func _show_result() -> void:
	var r: Dictionary = Run.s.result
	_title(r.title, UiStyle.GOOD if r.passed else UiStyle.ACCENT)
	var v := _panel(main)
	for line in r.lines:
		var l := UiStyle.label(line, 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(600, 0)
		v.add_child(l)
	if r.passed and r.reward > 0:
		v.add_child(UiStyle.label("+$%d" % r.reward, 26, Color(1, 0.8, 0.25)))
	var label := "CONTINUE"
	if r.gameover:
		label = "SEE RUN SUMMARY"
	elif r.passed:
		label = "TO THE SHOP"
	else:
		label = "RETRY PHASE"
	main.add_child(UiStyle.button(label, func(): Run.result_continue(), 24))


func _show_shop() -> void:
	var s: Dictionary = Run.s
	var market: bool = s.screen == "market"
	_title("BLACK MARKET" if market else "SHOP", Color(0.75, 0.45, 1.0) if market else UiStyle.ACCENT)
	if market:
		_text("Between stages. Enchant your cards with spells or buy rare goods.", 16, UiStyle.DIM)
	elif s.shop.get("interest", 0) > 0:
		_text("Interest: +$%d  ($1 per $5 held, max $%d)" % [s.shop.interest, Run.interest_cap()], 16, Color(1, 0.8, 0.25))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	main.add_child(grid)
	for i in s.shop.offers.size():
		grid.add_child(_offer_box(i, s.shop.offers[i]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	main.add_child(row)
	row.add_child(UiStyle.button("REROLL $%d" % Run.reroll_cost(), func(): _err(Run.reroll()), 16))
	var rm := UiStyle.button("REMOVE A CARD $%d" % Run.removal_cost(), func(): _open_deck("remove"), 16)
	rm.disabled = s.deck.size() <= RunData.MIN_DECK
	row.add_child(rm)
	var next := "NEXT STAGE" if market else ("TO THE BLACK MARKET" if Run.phase_name() == "boss" else "NEXT: %s" % RunData.PHASE_TITLES[RunData.PHASES[s.phase + 1]])
	row.add_child(UiStyle.button(next, func(): Run.leave_shop(), 18))


func _offer_box(i: int, o: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(250, 170)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var title := ""
	var kind := ""
	var desc := ""
	var color := UiStyle.TEXT
	match o.type:
		"item":
			var d: Dictionary = Content.def(o.id)
			title = d.name
			kind = "%s %s" % [d.rarity, d.kind]
			if not d.tags.is_empty():
				kind += "  " + Content.tags_text(o.id)
			desc = d.desc
			color = RunData.RARITY_COLORS[d.rarity]
		"spell":
			var d: Dictionary = Content.def(o.id)
			title = "Spell: " + d.name
			kind = "%s spell - pick a card" % d.rarity
			if not d.tags.is_empty():
				kind += "  " + Content.tags_text(o.id)
			desc = d.desc
			color = d.color
		"card":
			title = RunData.card_name(o.card)
			kind = "card for your deck (worth %d)" % CambioGame.point_value(o.card.rank, o.card.suit)
			desc = "Adds this card to your deck."
			if o.card.spell != "":
				desc += " " + Content.def(o.card.spell).desc
				color = Content.def(o.card.spell).color
	v.add_child(UiStyle.label(title, 18, color))
	v.add_child(UiStyle.label(kind, 12, UiStyle.DIM))
	var dl := UiStyle.label(desc, 13)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(220, 0)
	dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(dl)
	if o.sold:
		v.add_child(UiStyle.label("SOLD", 18, UiStyle.DIM))
		p.modulate = Color(1, 1, 1, 0.55)
	else:
		var b := UiStyle.button("BUY $%d" % Run.price(o), func(): _buy(i), 16)
		b.disabled = Run.price(o) > Run.s.gold
		v.add_child(b)
	return p


func _show_victory() -> void:
	_title("CIRCUIT CHAMPION", Color(1, 0.8, 0.25))
	_text("You beat all %d bosses. Keep going into endless stages, or cash out." % RunData.FINAL_STAGE)
	_stats_panel()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	main.add_child(row)
	row.add_child(UiStyle.button("ENDLESS MODE", func(): Run.choose_endless(), 22))
	row.add_child(UiStyle.button("END RUN", func(): Run.end_run(), 22))


func _show_gameover() -> void:
	var s: Dictionary = Run.s
	if s.won:
		_title("RUN COMPLETE", Color(1, 0.8, 0.25))
	else:
		_title("RUN OVER")
	var where := "stage %d, %s" % [s.stage, RunData.PHASE_TITLES[Run.phase_name()].to_lower()]
	_text("You reached %s.   Best ever: stage %d" % [where, Run.best_stage()], 18)
	_stats_panel()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	main.add_child(row)
	row.add_child(UiStyle.button("NEW RUN", func(): Run.new_run(), 22))
	row.add_child(UiStyle.button("MENU", func(): Run.abandon_run(), 22))


func _stats_panel() -> void:
	var st: Dictionary = Run.s.stats
	var v := _panel(main)
	v.add_child(UiStyle.label("STATS", 15, UiStyle.DIM))
	var rows := [
		["Games played", st.games], ["Games won", st.wins],
		["Bosses beaten", st.bosses], ["Best hand", "-" if st.best_score == 999 else str(st.best_score)],
		["Matches", st.matches], ["Missed matches", st.misses],
		["Cambios called", st.cambios], ["Gold earned", "$%d" % st.gold_earned],
		["Things bought", st.bought], ["Spells cast", st.spells],
		["Items used", st.items_used], ["Lives lost", st.lives_lost],
	]
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	v.add_child(grid)
	for r in rows:
		grid.add_child(UiStyle.label(r[0], 16, UiStyle.DIM))
		grid.add_child(UiStyle.label(str(r[1]), 16))


# =========================================================================
# Actions
# =========================================================================

func _buy(i: int) -> void:
	var o: Dictionary = Run.s.shop.offers[i]
	if o.type == "spell":
		pending_spell = i
		_open_deck("spell")
		return
	_err(Run.buy(i))
	if o.sold:
		Sfx.play("match")


func _open_deck(mode: String) -> void:
	deck_mode = mode
	deck_overlay.visible = true
	_fill_deck()


func _close_deck() -> void:
	deck_overlay.visible = false
	deck_mode = "view"
	pending_spell = -1


func _fill_deck() -> void:
	for c in deck_grid.get_children():
		c.queue_free()
	var deck: Array = Run.s.deck
	match deck_mode:
		"remove":
			deck_title.text = "REMOVE A CARD for $%d   (deck %d, minimum %d)" % [Run.removal_cost(), deck.size(), RunData.MIN_DECK]
		"spell":
			var sp: Dictionary = Content.def(Run.s.shop.offers[pending_spell].id)
			deck_title.text = "CAST %s on which card?  %s" % [sp.name.to_upper(), sp.desc]
		_:
			var red := 0
			var total := 0
			for c in deck:
				total += CambioGame.point_value(c.rank, c.suit)
				if c.rank == 13 and c.suit in [1, 2]:
					red += 1
			deck_title.text = "YOUR DECK: %d cards   average value %.1f   red kings %d" % [deck.size(), float(total) / maxi(1, deck.size()), red]
	var order: Array = range(deck.size())
	order.sort_custom(func(a, b):
		var ca: Dictionary = deck[a]
		var cb: Dictionary = deck[b]
		return ca.rank < cb.rank if ca.rank != cb.rank else ca.suit < cb.suit)
	for idx in order:
		var c: Dictionary = deck[idx]
		var b := Button.new()
		b.text = RunData.short_card(c)
		b.custom_minimum_size = Vector2(88, 40)
		b.add_theme_font_size_override("font_size", 18)
		var col := Color(0.95, 0.35, 0.3) if c.suit in [1, 2] else UiStyle.TEXT
		if c.spell != "":
			col = Content.def(c.spell).color
			b.text += "*"
			b.tooltip_text = RunData.card_name(c) + "\n" + Content.def(c.spell).desc
		else:
			b.tooltip_text = RunData.card_name(c)
		b.add_theme_color_override("font_color", col)
		b.disabled = deck_mode == "view" or (deck_mode == "spell" and c.spell != "")
		var i: int = idx
		b.pressed.connect(func(): _deck_click(i))
		deck_grid.add_child(b)


func _deck_click(index: int) -> void:
	Sfx.play("click")
	match deck_mode:
		"remove":
			if _err(Run.remove_card(index)):
				_close_deck()
		"spell":
			if _err(Run.buy(pending_spell, index)):
				Sfx.play("match")
				_close_deck()


func _err(e: String) -> bool:
	if e != "":
		show_toast(e)
		return false
	return true


func show_toast(text: String) -> void:
	toast.text = text
	if _toast_tween:
		_toast_tween.kill()
	toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.5)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.8)

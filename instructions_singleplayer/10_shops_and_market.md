# Chapter 10 — Shops and the Market (the `Run` autoload, part 4)

Matches file: `scripts/run/run.gd`, the "Shops" section (`has_charm` … `_card_price`)

There are two kinds of shop:

| | **Shop** (after every phase) | **Market** (between stages, after the boss shop) |
|---|---|---|
| Offers | 2 charms/items + 2 normal cards | 3 spells + 1 special card + 1 rare/legendary item |
| Reroll | $2, +1 per reroll | $3, +1 per reroll |
| Interest | +$1 per $5 held (max 5, or 10 with Piggy Bank) | none |
| Also | sell slots, remove a card from your deck | same |

Both use the **same code**. Only `s.shop.kind` differs.

## 10.1 Opening

```gdscript
func open_shop() -> void:
	var interest := mini(interest_cap(), s.gold / 5)    # reward saving money, like Balatro
	_earn(interest)
	s.shop = {"kind": "shop", "offers": _roll_offers("shop"), "rerolls": 0,
		"removals": s.shop.get("removals", 0), "interest": interest}
	s.screen = "shop"
	save()
	changed.emit()


func open_market() -> void:
	s.shop = {"kind": "market", "offers": _roll_offers("market"), "rerolls": 0,
		"removals": s.shop.get("removals", 0), "interest": 0}
	s.screen = "market"
	save()
	changed.emit()
```

The offers are stored **in `s`**. Saving and loading in the middle of a shop shows the same offers.
Otherwise players could reroll for free by quitting and loading.

## 10.2 An offer is a small dict

```python
{"type": "item",  "id": "hourglass", "price": 5, "sold": False}
{"type": "card",  "card": {"rank": 13, "suit": 0, "spell": ""}, "price": 5, "sold": False}
{"type": "spell", "id": "bounty", "price": 5, "sold": False}
```

```gdscript
func _roll_offers(kind: String) -> Array:
	var out: Array = []
	if kind == "shop":
		for i in 2:
			out.append(_item_offer(RunData.rarity_roll(_rng, s.stage), out))
		for i in 2:
			var c := {"rank": _rng.randi_range(1, 13), "suit": _rng.randi_range(0, 3), "spell": ""}
			out.append({"type": "card", "card": c, "price": _card_price(c), "sold": false})
	else:
		var spells: Array = Content.ids("spell")
		_shuffle(spells)
		for i in 3:
			var sp: Dictionary = Content.def(spells[i])
			out.append({"type": "spell", "id": spells[i], "price": sp.price, "sold": false})
		var special := _special_card()
		out.append({"type": "card", "card": special, "price": _card_price(special) + (3 if special.spell != "" else 0), "sold": false})
		out.append(_item_offer("legendary" if _rng.randf() < 0.35 else "rare", out))
	return out
```

Picking an item of a given rarity, skipping charms you already own and duplicates in this shop:

```gdscript
func _item_offer(rarity: String, taken: Array) -> Dictionary:
	var pool: Array = []
	for id in Content.shop_ids():                      # charms + items + instants, in data order
		var d: Dictionary = Content.def(id)
		if d.rarity != rarity or (d.kind == "charm" and has_charm(id)):
			continue
		if taken.any(func(o): return o.get("id", "") == id):     # Python: any(o.get("id") == id for o in taken)
			continue
		pool.append(id)
	if pool.is_empty() and rarity != "common":
		return _item_offer("common", taken)                      # fall back instead of crashing
	var id: String = pool[_rng.randi_range(0, pool.size() - 1)]
	return {"type": "item", "id": id, "price": Content.def(id).price, "sold": false}
```

The market's **special card** is either a black king (worth −1) or a low card that already carries a spell:

```gdscript
func _special_card() -> Dictionary:
	if _rng.randf() < 0.4:
		return {"rank": 13, "suit": [0, 3][_rng.randi_range(0, 1)], "spell": ""}
	var spells: Array = Content.ids("spell")
	return {"rank": _rng.randi_range(1, 4), "suit": _rng.randi_range(0, 3), "spell": spells[_rng.randi_range(0, spells.size() - 1)]}


func _card_price(c: Dictionary) -> int:     # better (lower) cards cost more
	var v := CambioGame.point_value(c.rank, c.suit)
	if v < 0:
		return 5
	if v <= 2:
		return 4
	if v <= 5:
		return 3
	return 2
```

## 10.3 Buying

Every shop action follows the same shape:
**validate → return an error string, or change `s` → `save()` → `changed.emit()` → return `""`.**

```gdscript
## `target` is a deck index (spell offers only).
func buy(index: int, target: int = -1) -> String:
	var offers: Array = s.shop.offers
	if index < 0 or index >= offers.size():
		return "No such offer."
	var o: Dictionary = offers[index]
	if o.sold:
		return "Already sold."
	var cost := price(o)
	if s.gold < cost:
		return "Not enough gold."
	match o.type:
		"item":
			var d: Dictionary = Content.def(o.id)
			if d.kind == "instant":
				_fire_item(o.id, "purchase", {"seat": PLAYER})   # runs the item's "purchase" effects (Heart: gain_life)
			else:
				if s.slots.size() >= RunData.MAX_SLOTS:
					return "All %d slots are full. Sell something first." % RunData.MAX_SLOTS
				if d.kind == "charm" and has_charm(o.id):
					return "You already have that charm."
				s.slots.append(o.id)
		"card":
			s.deck.append(o.card.duplicate())          # copy! (dicts are references, like Python)
		"spell":
			if target < 0 or target >= s.deck.size():
				return "Pick a card for the spell."
			if s.deck[target].spell != "":
				return "That card already carries a spell."
			s.deck[target].spell = o.id
			s.stats.spells += 1
	s.gold -= cost                                     # pay only after every check passed
	o.sold = true
	s.stats.bought += 1
	save()
	changed.emit()
	return ""
```

**Spells go on a card in your deck.** The hub screen first asks "which card?" (a deck overlay in *spell* mode,
Chapter 11) and then calls `buy(index, deck_index)`.
That card keeps the spell for the rest of the run, because `start_game` deals from `s.deck`.

## 10.4 Selling, rerolling, removing

```gdscript
func price(offer: Dictionary) -> int:
	return maxi(1, int(offer.price) - int(stat("shop_discount", 0)))   # Coupon, Clearance Sale, ...

func reroll_cost() -> int:
	return (3 if s.shop.kind == "market" else 2) + s.shop.rerolls

func removal_cost() -> int:
	return 3 + s.shop.get("removals", 0)          # rises for the whole run

func sell_value(slot: int) -> int:
	return maxi(1, int(Content.def(s.slots[slot]).price) / 2)


func remove_card(index: int) -> String:
	if s.deck.size() <= RunData.MIN_DECK:
		return "Your deck can't go below %d cards." % RunData.MIN_DECK
	...
	s.deck.remove_at(index)
	save()
	changed.emit()
	return ""
```

**Removing cards is deck thinning.** Removing the 10s and Jacks makes your average draw lower.
`MIN_DECK` and the rising cost keep it from being too strong.

## 10.5 Leaving

```gdscript
func leave_shop() -> void:
	if s.screen == "shop":
		if phase_name() == "boss":
			open_market()           # after the boss, the special market comes next
		else:
			s.phase += 1
			s.attempt = 0
			begin_phase()
	elif s.screen == "market":
		s.stage += 1
		_record_profile()
		_setup_stage()              # new boss, phase 0, harder numbers
```

## 10.6 Adding things to the shop

| You want | Do this |
|---|---|
| A new charm/item | add a row (with its `effects`) to `scripts/content/charms.gd` or `items.gd` (Chapter 5.8). It shows up in shops automatically. |
| A new instant (like Heart) | add a row with `"kind": "instant"` and a `{"on": "purchase", "do": ...}` effect; no change in `buy` |
| A new spell | add a row to `scripts/content/spells.gd` with hook/trigger effects (Chapter 5.3, 5.7) |
| A different shop layout | change `_roll_offers` only |

## Check it works

```gdscript
extends SceneTree
func _init() -> void:
	var run = load("res://scripts/run/run.gd").new()
	run.headless = true
	root.add_child(run)
	run.new_run("SHOPS")
	run.s.gold = 50
	run.open_shop()
	for i in run.s.shop.offers.size():
		print(i, ": ", run.s.shop.offers[i])
	print("buy 0 -> '", run.buy(0), "'  gold now ", run.s.gold, "  slots ", run.s.slots)
	run.open_market()
	print("spell on card 0 -> '", run.buy(0, 0), "'  card 0 = ", run.s.deck[0])
	run.delete_save()
	quit()
```

Expected: interest of $5, a list of offers, an empty error string `''` for each buy, and card 0 now carrying a spell.

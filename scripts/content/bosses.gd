extends RefCounted
class_name ContentBosses
## Boss roster. The order matters: runs pick bosses by index into this list.

const LIST := [
	{"id": "dealer", "tier": 1, "name": "The Dealer", "cheat": "marked_deck", "tags": ["vision"]},
	{"id": "vex", "tier": 2, "name": "Madame Vex", "cheat": "xray", "tags": ["vision"]},
	{"id": "rat_king", "tier": 3, "name": "The Rat King", "cheat": "pickpocket", "tags": ["tempo"]},
	{"id": "old_grin", "tier": 2, "name": "Old Grin", "cheat": "slippery", "tags": ["defense"]},
	{"id": "accountant", "tier": 1, "name": "The Accountant", "cheat": "crooked", "tags": ["score"]},
	{"id": "hollow_jack", "tier": 2, "name": "Hollow Jack", "cheat": "short_hand", "tags": ["tempo"]},
	{"id": "widow", "tier": 1, "name": "The Widow", "cheat": "blindfold", "tags": ["vision", "curse"]},
	{"id": "house", "tier": 2, "name": "The House", "cheat": "overtime", "tags": ["tempo"]},
	{"id": "heiress", "tier": 3, "name": "The Heartbound Heiress", "cheats": ["heart_seal", "heartbreak"], "scene": "res://characters/heartbound_heiress/heiress.tscn", "tags": ["hearts", "curse"]},
]

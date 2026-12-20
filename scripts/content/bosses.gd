extends RefCounted
class_name ContentBosses
## Boss roster. The order matters: runs pick bosses by index into this list.

const LIST := [
	{"id": "dealer", "name": "The Dealer", "cheat": "marked_deck", "tags": ["vision"]},
	{"id": "vex", "name": "Madame Vex", "cheat": "xray", "tags": ["vision"]},
	{"id": "rat_king", "name": "The Rat King", "cheat": "pickpocket", "tags": ["tempo"]},
	{"id": "old_grin", "name": "Old Grin", "cheat": "slippery", "tags": ["defense"]},
	{"id": "accountant", "name": "The Accountant", "cheat": "crooked", "tags": ["score"]},
	{"id": "hollow_jack", "name": "Hollow Jack", "cheat": "short_hand", "tags": ["tempo"]},
	{"id": "widow", "name": "The Widow", "cheat": "blindfold", "tags": ["vision", "curse"]},
	{"id": "house", "name": "The House", "cheat": "overtime", "tags": ["tempo"]},
	{"id": "heiress", "name": "The Heartbound Heiress", "cheats": ["heart_seal", "heartbreak"], "scene": "res://characters/heartbound_heiress/heiress.tscn", "tags": ["hearts", "curse"]},
]

extends Node
## `Cosmetics` autoload: the local player's chosen character and hat, saved in
## settings.cfg.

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
	_apply({"character": id, "hat": look.hat})


func set_hat(id: String) -> void:
	_apply({"character": look.character, "hat": id})


func _apply(new_look: Dictionary) -> void:
	new_look = CosmeticData.sanitize(new_look)
	if new_look == look:
		return
	look = new_look
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)   # keep other sections
	cfg.set_value("cosmetics", "character", look.character)
	cfg.set_value("cosmetics", "hat", look.hat)
	cfg.save(SETTINGS_PATH)
	changed.emit()

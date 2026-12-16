@tool
class_name AvatarBand
extends HBoxContainer

## The room's band on stage: one avatar sticker per player, side by side above the roster of the
## waiting room. A player who is ready jumps (the CHEER pose, with the pose pop), the others
## stand. `show_players()` can be called on every roster refresh: a sticker that already shows
## the same thing does not pop again.
##
## Inert in the editor: the scene is authored empty.

## Size of each sticker's slot and how much bigger the sprite is drawn (`AvatarSticker.overflow`).
@export var slot_size: float = 96.0
@export_range(0.5, 4.0, 0.05) var sticker_overflow: float = 1.6

var _stickers: Array[AvatarSticker] = []


## `players`: one {"avatar": AvatarDef, "ready": bool} per seat, in roster order.
func show_players(players: Array) -> void:
	while _stickers.size() > players.size():
		var gone: AvatarSticker = _stickers.pop_back()
		remove_child(gone)
		gone.queue_free()
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	for index: int in players.size():
		var entry: Dictionary = players[index]
		var pose: AvatarCatalog.Pose = AvatarCatalog.Pose.CHEER if bool(entry.get("ready", false)) else AvatarCatalog.Pose.IDLE
		var def: AvatarDef = entry.get("avatar") as AvatarDef
		if index >= _stickers.size():
			var sticker: AvatarSticker = AvatarSticker.make(def, catalog.frame_of(pose), slot_size, sticker_overflow)
			add_child(sticker)
			_stickers.append(sticker)
		else:
			_stickers[index].show_avatar(def, catalog.frame_of(pose))


func sticker_count() -> int:
	return _stickers.size()


func sticker(index: int) -> AvatarSticker:
	return _stickers[index] if index >= 0 and index < _stickers.size() else null

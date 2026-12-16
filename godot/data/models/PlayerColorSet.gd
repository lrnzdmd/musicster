@tool
class_name PlayerColorSet
extends Resource

## The identity colours of the players (seat ring, avatar, chat name), in seat order.
##
## Shipped as `data/look/player_colors.tres` and read by `NetworkManager.player_color()`. A
## player's colour is worked out from its peer id, so every peer must run the same list: it
## ships with the game and is the same for both themes.

const DEFAULT_PATH: String = "res://data/look/player_colors.tres"

## One colour per seat, in order; the list repeats when there are more players than colours.
## The first is the house colour (the card wedges).
@export var colors: Array[Color] = [
	Color(0, 0.843, 0.922, 1),
	Color(1, 0.164706, 0.427451, 1),
	Color(1, 0.901961, 0, 1),
	Color(0.176, 0.804, 0.373, 1),
	Color(0.549, 0.275, 0.949, 1),
	Color(0.97, 0.55, 0.2, 1),
	Color(0.15, 0.45, 0.9, 1),
	Color(0.85, 0.3, 0.75, 1),
]

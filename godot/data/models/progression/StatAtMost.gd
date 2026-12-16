@tool
class_name StatAtMost
extends StatAtLeast

## A stat staying at or under a value; made for the checks of `MatchEnd` ("won without spending a
## token": `tokens_spent` match scope at most 0). It has no progress bar.


func progress(_stats: ProgressSnapshot) -> Vector2i:
	return Vector2i.ZERO


func _passes(current: int) -> bool:
	return current <= value

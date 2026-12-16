class_name PowerSpec
extends RefCounted

## One power: what kind it is, what it costs by default and how long it lasts.
## The catalogue of every power is `PowerCatalog`; a mode lists the ones it offers
## (`BaseGameMode.available_powers()`) and may change a spec (`BaseGameMode.power_spec()`).

enum Kind {
	## Fired at opponents: it makes their answer harder.
	DISTURB,
	## Fired at yourself: it makes your own answer easier.
	HELP,
}

enum Limit {
	NONE,
	## Usable once per turn of the firing player.
	ONCE_PER_TURN,
	## Usable once per match.
	ONCE_PER_MATCH,
}

var id: String = ""
var kind: Kind = Kind.DISTURB
## Audio powers change what the target hears; `earmuffs` blocks them.
var audio: bool = false
## Default price in tokens; the mode's rules may change it (`<id>_cost`).
var cost: int = 1
## How long the effect stays on its target, in seconds. 0 = instant (no lasting effect).
var seconds: float = 0.0
## Seconds before the same power can be fired again (shared by every opponent for a
## disturbance, per player for a help).
var cooldown: float = 0.0
var limit: Limit = Limit.NONE
## The power works on the option cards, so it is not offered where they are hidden (Hardcore).
var needs_options: bool = false
## A number the effect uses: seconds stolen (`time_steal`) or given back (`encore`).
var amount: float = 0.0
## True for a help that waits for the player's next answer (`double_down`).
var armed: bool = false


static func make(p_id: String, p_kind: Kind, p_cost: int, p_seconds: float, p_cooldown: float) -> PowerSpec:
	var spec := PowerSpec.new()
	spec.id = p_id
	spec.kind = p_kind
	spec.cost = p_cost
	spec.seconds = p_seconds
	spec.cooldown = p_cooldown
	return spec


func copy() -> PowerSpec:
	var spec := PowerSpec.make(id, kind, cost, seconds, cooldown)
	spec.audio = audio
	spec.limit = limit
	spec.needs_options = needs_options
	spec.amount = amount
	spec.armed = armed
	return spec


func is_help() -> bool:
	return kind == Kind.HELP

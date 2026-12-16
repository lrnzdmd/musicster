class_name TeamsGameMode
extends ClassicGameMode

## *A Squadre* (docs/GAME_DESIGN_PROPOSALS.md §1.4): Classic in two teams. The seats alternate
## between the teams, so turns alternate too; each team shares one timeline, places on it in
## turn and talks in a chat only its members read. The other team bets, as in Classic, and a
## stolen card goes to the thief's team. The first team to `timeline_length` cards wins.

const TEAMS: int = 2

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_A_SQUADRE")
	min_players = 4
	max_players = 8

func make_variant() -> ClassicVariant:
	return TeamsVariant.new()

## Two teams of the same size.
func roster_error(players: int) -> String:
	var error: String = super.roster_error(players)
	if error.is_empty() and players % TEAMS != 0:
		return tr("TM_NEEDS_EVEN")
	return error

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_TEAMS") % [int(rules.get("timeline_length", 0)), int(rules.get("starting_tokens", 0))]

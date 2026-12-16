class_name ProgressStats
extends RefCounted

## The one list of valid stat keys (docs/ACHIEVEMENTS_PLAN.md §3.2). Events move stats, achievements
## read them: a condition that names a key missing here fails `tests/test_achievements.tscn`.
## Keys are saved in `user://progression.json`: never rename a shipped one.
##
## A family key carries a suffix after `@` (`matches_won@classic`): its base is listed, the suffix is
## free (a mode id).

const CARDS_RIGHT: StringName = &"cards_right"
const CARDS_WRONG: StringName = &"cards_wrong"
const STEALS: StringName = &"steals"
const SONGS_NAMED: StringName = &"songs_named"
const TIMEOUTS: StringName = &"timeouts"
const TOKENS_SPENT: StringName = &"tokens_spent"
const BETS_PLACED: StringName = &"bets_placed"
const TOKEN_CAP_REACHED: StringName = &"token_cap_reached"
const MATCHES_PLAYED: StringName = &"matches_played"
const MATCHES_WON: StringName = &"matches_won"
const ROOMS_HOSTED: StringName = &"rooms_hosted"
const DECKS_BUILT: StringName = &"decks_built"
const FOILS_SET: StringName = &"foils_set"
const DAYS_PLAYED_STREAK: StringName = &"days_played_streak"
## Families by avatar id (`avatar_matches@slash`): the matches played and won wearing that character.
const AVATAR_MATCHES: StringName = &"avatar_matches"
const AVATAR_WINS: StringName = &"avatar_wins"
## Matches won wearing the musician of the day (`Avatars.daily_def`).
const DAILY_AVATAR_WINS: StringName = &"daily_avatar_wins"
## Tutorial intros dismissed / viewed (`Tutorials`).
const TUTORIALS_COMPLETED: StringName = &"tutorials_completed"

const ALL: Array[StringName] = [
	CARDS_RIGHT, CARDS_WRONG, STEALS, SONGS_NAMED, TIMEOUTS, TOKENS_SPENT, BETS_PLACED,
	TOKEN_CAP_REACHED, MATCHES_PLAYED, MATCHES_WON, ROOMS_HOSTED, DECKS_BUILT, FOILS_SET,
	DAYS_PLAYED_STREAK, AVATAR_MATCHES, AVATAR_WINS, DAILY_AVATAR_WINS, TUTORIALS_COMPLETED,
]

## stat -> the stats whose event resets its streak (`cards_wrong` breaks the `cards_right` run).
const STREAK_BREAKERS: Dictionary = {
	CARDS_WRONG: [CARDS_RIGHT],
}

const FAMILY_SEPARATOR: String = "@"


## True for a listed key or a `base@suffix` whose base is listed.
static func is_valid(key: StringName) -> bool:
	return ALL.has(StringName(base_of(key)))


static func base_of(key: StringName) -> String:
	return String(key).get_slice(FAMILY_SEPARATOR, 0)


## `matches_won` + `classic` -> `matches_won@classic`.
static func family(base: StringName, suffix: StringName) -> StringName:
	return StringName("%s%s%s" % [base, FAMILY_SEPARATOR, suffix])

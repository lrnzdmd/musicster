@tool
class_name JuiceProfile
extends Resource

## Every juice number of the game, in ONE inspector: durations, scales, curves, flashes, shakes.
##
## `data/juice/default.tres` is the project-wide profile; `JuiceProfile.get_default()` returns
## it. A component exports `juice: JuiceProfile` and falls back to the default when it is empty
## (`JuiceProfile.resolve(juice)`), so restyling the whole game is one file and restyling one
## node is one inspector field.
##
## Each field is one component's juice (`SeatJuice`, `ClockJuice`, …), grouped by *use*, and
## each lives in its own file (`data/juice/hud/seat.tres`, `data/juice/cards/card.tres`, …) so an
## artist can open just the domain they are tuning. The values are read when an animation
## starts, so an edit shows on the next play — press the preview buttons in
## `tools/juice_showcase.tscn` to see it without starting a match. `data/look/default.tres`
## (`LookProfile`) points at this file next to the other look files.
##
## Extending: a new effect is a new field on the component's group (with its default), a new
## component is a new group class plus one field here, saved to its own file under
## `data/juice/`. A `.tres` saved before the field existed keeps loading and gets the script
## default.

const DEFAULT_PATH: String = "res://data/juice/default.tres"

@export_group("HUD")
## Player seats: pips, tokens, points, status chip, active-turn grow and breath (`hud/seat.tres`).
@export var seat: SeatJuice = SeatJuice.new()
## The token wallet: gain, spend and the pulse of the last token (`hud/wallet.tres`).
@export var wallet: WalletJuice = WalletJuice.new()
## The strip of active power effects (`hud/effects.tres`).
@export var effects: EffectsJuice = EffectsJuice.new()
## The turn clock: urgency, pause and tick (`hud/clock.tres`).
@export var clock: ClockJuice = ClockJuice.new()
## The phase banner over the table (`hud/banner.tres`).
@export var banner: BannerJuice = BannerJuice.new()
## The turn-change stinger and its tape drop (`hud/stinger.tres`).
@export var stinger: StingerJuice = StingerJuice.new()
## The bars of the cassette VU meter (`hud/vu_meter.tres`).
@export var vu_meter: VuMeterJuice = VuMeterJuice.new()
## The "ULTIMI BRANI" list beside the table: the newest song's pop-in (`hud/recent_songs.tres`).
@export var recent_songs: RecentSongsJuice = RecentSongsJuice.new()
## The bets list beside the Classic table: fade, a bet's pop-in, the winning bet (`hud/bet_ledger.tres`).
@export var bet_ledger: BetLedgerJuice = BetLedgerJuice.new()
## The achievements: the unlock toast and the Achievements modal's rows (`progression.tres`).
@export var progression: ProgressionJuice = ProgressionJuice.new()
## The tutorials: the guide walking in, the speech bubble and the page turns (`tutorial.tres`).
@export var tutorial: TutorialJuice = TutorialJuice.new()

@export_group("Cards")
## Song cards: flip, verdict, hover, shadow and foil motion (`cards/card.tres`).
@export var card: CardJuice = CardJuice.new()
## Power cards in the power bar (`cards/power_card.tres`).
@export var power_card: PowerCardJuice = PowerCardJuice.new()
## Timeline slots: open, bet, pulse and width (`cards/slot.tres`).
@export var slot: SlotJuice = SlotJuice.new()

@export_group("Buttons")
## Hover and press of every juicy button (`buttons.tres`).
@export var buttons: ButtonsJuice = ButtonsJuice.new()

@export_group("Modals")
## Modals opening, closing and the countdown (`modals.tres`).
@export var modals: ModalJuice = ModalJuice.new()

@export_group("Drag & Flight")
## Picking up, dragging and flying cards across the table (`flight.tres`).
@export var flight: FlightJuice = FlightJuice.new()

@export_group("Table feel")
## The deck pile and the tilt of the placed cards (`table.tres`).
@export var table: TableJuice = TableJuice.new()

@export_group("Powers")
## How hard the powers hit when they fire (`powers.tres`).
@export var powers: PowerFxJuice = PowerFxJuice.new()

@export_group("Screens")
## The background crossfade between screens and the chat dock (`screens.tres`).
@export var screens: ScreenJuice = ScreenJuice.new()

static var _default: JuiceProfile = null

## The project-wide profile, loaded once. Falls back to script defaults if the file is missing.
static func get_default() -> JuiceProfile:
	if _default == null:
		if ResourceLoader.exists(DEFAULT_PATH):
			_default = load(DEFAULT_PATH) as JuiceProfile
		if _default == null:
			_default = JuiceProfile.new()
	return _default

## `override` when a node sets one, the project default otherwise.
static func resolve(override: JuiceProfile) -> JuiceProfile:
	return override if override != null else get_default()

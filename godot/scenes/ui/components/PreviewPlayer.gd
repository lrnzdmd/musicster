@tool
class_name PreviewPlayer
extends Node

## Plays a card's audio preview, ducking the music; one owner for every modal that previews.
##
## Only one preview plays at a time. Starting one ducks the lobby music, stopping it (or
## leaving the tree) restores it. Audio goes through AudioDirector (in RAM, never to disk).
## Inert in the editor: it never touches the autoloads there.

## A card's preview started (`playing` true) or ended (false). Switching cards emits the old
## card's `false` first, then the new card's `true`.
signal playing_changed(card: Card, playing: bool)

## The card whose preview is running, or null.
var current_card: Card = null


## True when `card`'s preview is the one running. Cards are compared by their audio (preview
## URL or local file), so the same song listed in the library, the search results and the deck
## counts as one.
func is_playing(card: Card) -> bool:
	return current_card != null and card != null and not card.audio_ref().is_empty() and card.audio_ref() == current_card.audio_ref()


## Starts `card`'s preview, replacing any running one. Cards without audio are ignored.
func play(card: Card) -> void:
	if Engine.is_editor_hint() or card == null or card.audio_ref().is_empty():
		return
	if current_card != null:
		var previous: Card = current_card
		current_card = null
		playing_changed.emit(previous, false)
	SoundManager.play_chip_clack()
	AudioDirector.duck_lobby_music()
	if card.is_local():
		AudioDirector.play_preview_file(card.local_path)
	else:
		AudioDirector.play_preview_url(card.url)
	current_card = card
	playing_changed.emit(card, true)


## Stops the running preview and brings the music back. Does nothing when none runs.
func stop() -> void:
	if current_card == null:
		return
	var previous: Card = current_card
	current_card = null
	AudioDirector.stop_stream()
	AudioDirector.restore_lobby_music()
	playing_changed.emit(previous, false)


## The button behaviour: stops when `card` is playing, plays it otherwise. A preview that
## already died (download or decode failure) counts as not playing, so a second press retries.
func toggle(card: Card) -> void:
	if is_playing(card) and AudioDirector.has_stream():
		stop()
	else:
		play(card)


func _exit_tree() -> void:
	# The owner is going away: silence the preview and restore the music, without signalling
	# listeners that are being torn down too.
	if Engine.is_editor_hint() or current_card == null:
		return
	current_card = null
	AudioDirector.stop_stream()
	AudioDirector.restore_lobby_music()

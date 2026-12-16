@tool
class_name ButtonsJuice
extends Resource

## Juice of ButtonJuice: hover and press feedback of every button.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.
##
## Two looks, picked by `ButtonJuice.style`: GAME for the match HUD and action bars (a clear
## grow and a deep press), LOBBY for the main menu (smaller on purpose: the theme's pressed box
## already drops its shadow, so the lobby only adds the give).

@export_group("Game")
## Match buttons: grow on hover (`enter`), back to rest when the mouse leaves (`exit`).
@export var hover: HoverSpec = HoverSpec.make(1.04, TweenSpec.make(0.10, Tween.TRANS_BACK, Tween.EASE_OUT), TweenSpec.make(0.12, Tween.TRANS_QUAD, Tween.EASE_OUT))
## Match buttons: sink to `scale` on button down (`enter`), back to the hover size or rest on
## button up (`exit`).
@export var press: HoverSpec = HoverSpec.make(0.95, TweenSpec.make(0.05, Tween.TRANS_QUAD, Tween.EASE_OUT), TweenSpec.make(0.12, Tween.TRANS_BACK, Tween.EASE_OUT))

@export_group("Lobby")
## Lobby buttons: grow on hover (`enter`), back to rest when the mouse leaves (`exit`).
@export var lobby_hover: HoverSpec = HoverSpec.make(1.02, TweenSpec.make(0.12, Tween.TRANS_QUAD, Tween.EASE_OUT), TweenSpec.make(0.12, Tween.TRANS_CUBIC, Tween.EASE_OUT))
## Lobby buttons: sink to `scale` on button down (`enter`), back to the hover size on button
## up (`exit`).
@export var lobby_press: HoverSpec = HoverSpec.make(0.985, TweenSpec.make(0.05, Tween.TRANS_QUAD, Tween.EASE_OUT), TweenSpec.make(0.10, Tween.TRANS_QUAD, Tween.EASE_OUT))
## Lobby buttons: the confirmation punch when a menu entry opens its modal — grow to `scale`
## (`enter`), then back to rest (`exit`).
@export var lobby_punch: HoverSpec = HoverSpec.make(1.04, TweenSpec.make(0.07, Tween.TRANS_BACK, Tween.EASE_OUT), TweenSpec.make(0.12, Tween.TRANS_BACK, Tween.EASE_OUT))

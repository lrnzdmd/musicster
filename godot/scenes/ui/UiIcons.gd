class_name UiIcons
extends RefCounted

## The icons of the interface, for the buttons that get theirs from code. They are Lucide icons
## (https://lucide.dev/icons/, ISC licence, `assets/textures/ui/icons/LICENSE-lucide.txt`), white
## strokes on a transparent ground: a button colours them with its theme's `icon_*_color`
## (`IconPrimary`, `IconSecondary`, `ActionGo`, ... in both themes), so one file serves every
## look. A button whose icon never changes simply has it in its scene (`icon = ...`); only an
## icon picked at run time is named here. To use another Lucide icon, drop its SVG in that folder
## (`currentColor` -> `#ffffff`) and add a constant.

const SETTINGS: Texture2D = preload("res://assets/textures/ui/icons/settings.svg")
const CLOSE: Texture2D = preload("res://assets/textures/ui/icons/x.svg")
const PLAY: Texture2D = preload("res://assets/textures/ui/icons/play.svg")
const PAUSE: Texture2D = preload("res://assets/textures/ui/icons/pause.svg")
const STOP: Texture2D = preload("res://assets/textures/ui/icons/square.svg")
const PREVIOUS: Texture2D = preload("res://assets/textures/ui/icons/chevron_left.svg")
const NEXT: Texture2D = preload("res://assets/textures/ui/icons/chevron_right.svg")
const DROP_DOWN: Texture2D = preload("res://assets/textures/ui/icons/chevron_down.svg")
const LISTEN: Texture2D = preload("res://assets/textures/ui/icons/volume_2.svg")
const PLUS: Texture2D = preload("res://assets/textures/ui/icons/plus.svg")
const MINUS: Texture2D = preload("res://assets/textures/ui/icons/minus.svg")
const GO: Texture2D = preload("res://assets/textures/ui/icons/arrow_right.svg")
const CHECK: Texture2D = preload("res://assets/textures/ui/icons/check.svg")
const WARNING: Texture2D = preload("res://assets/textures/ui/icons/triangle_alert.svg")

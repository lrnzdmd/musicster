@tool
class_name BackgroundColors
extends Resource

## What the animated background (`background_neo.gdshader`) changes between the two themes:
## the colours and how strong the shading is. Everything else — the wedge shapes, motion,
## pattern, music response — is shared by both themes in `assets/materials/bg_mat.tres`.
##
## Shipped as `data/look/background_dark.tres` and `data/look/background_light.tres`;
## `MusicBackground` copies the shared material and pushes these values on it. Each field has
## the name of the shader uniform it sets.

const DARK_PATH: String = "res://data/look/background_dark.tres"
const LIGHT_PATH: String = "res://data/look/background_light.tres"

@export_group("Base")
## The flat colour behind everything.
@export var background_color: Color = Color(0.063, 0.051, 0.133, 1)
## The ink outlines around the wedges.
@export var outline_color: Color = Color(0.035, 0.028, 0.075, 1)
## How dark the hard drop shadows of the wedges are.
@export_range(0.0, 1.0, 0.01) var shadow_opacity: float = 0.45
## How visible the halftone dots are.
@export_range(0.0, 0.3, 0.005) var halftone_intensity: float = 0.06

@export_group("Pattern")
## Colour of the background pattern.
@export var bg_pattern_color: Color = Color(0.18, 0.14, 0.32, 1)
## How visible the background pattern is.
@export_range(0.0, 1.0, 0.01) var bg_pattern_opacity: float = 0.45
## How much the pattern bands take the colour of the wedges.
@export_range(0.0, 0.4, 0.005) var bg_band_tint: float = 0.18

@export_group("Wedges")
## Bottom-right corner, outermost wedge (sub-bass).
@export var wedge_br_1: Color = Color(0.343, 0.228, 0.552, 1)
## Bottom-right corner, 2nd wedge (bass).
@export var wedge_br_2: Color = Color(0.221, 0.496, 0.369, 1)
## Bottom-right corner, 3rd wedge (mids).
@export var wedge_br_3: Color = Color(0.167, 0.479, 0.547, 1)
## Bottom-right corner, innermost wedge (treble peaks).
@export var wedge_br_4: Color = Color(0.644, 0.566, 0.135, 1)
## Top-left corner, outer wedge (bass).
@export var wedge_tl_1: Color = Color(0.343, 0.228, 0.552, 1)
## Top-left corner, inner wedge (low-mids).
@export var wedge_tl_2: Color = Color(0.167, 0.479, 0.547, 1)
## Top-right corner, outer wedge (mids).
@export var wedge_tr_1: Color = Color(0.221, 0.496, 0.369, 1)
## Top-right corner, inner wedge (high-mids).
@export var wedge_tr_2: Color = Color(0.17, 0.146, 0.299, 1)
## Bottom-left corner, outer wedge (low-mids).
@export var wedge_bl_1: Color = Color(0.167, 0.479, 0.547, 1)
## Bottom-left corner, inner wedge (high-mids).
@export var wedge_bl_2: Color = Color(0.221, 0.496, 0.369, 1)
## Left-edge wedge (high-mids).
@export var wedge_left: Color = Color(0.17, 0.146, 0.299, 1)
## Right-edge wedge (mids).
@export var wedge_right: Color = Color(0.17, 0.146, 0.299, 1)


## Sets every field on `mat` as the shader uniform of the same name.
func apply_to(mat: ShaderMaterial) -> void:
	for prop: Dictionary in get_property_list():
		var usage: int = int(prop["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			mat.set_shader_parameter(prop["name"], get(prop["name"]))

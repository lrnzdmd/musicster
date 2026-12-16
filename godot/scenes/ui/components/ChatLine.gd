@tool
class_name ChatLine
extends HBoxContainer

## One chat message: the sender's avatar face in its disc, then the text. The node tree lives in
## `ChatLine.tscn`; `ChatBox` instances one per message and fills it.
##
## Inert in the editor: the scene is authored empty.

const SCENE_PATH: String = "res://scenes/ui/components/ChatLine.tscn"
## Diameter of the face disc.
const FACE_SIZE: float = 26.0


static func create() -> ChatLine:
	return (load(SCENE_PATH) as PackedScene).instantiate() as ChatLine


## `face` is the sender's character (null shows the initial of `sender_name`); `role` is the
## text's theme role (`ChatMessageSelf` / `ChatMessagePeer`).
func setup(sender_name: String, text: String, role: StringName, face: AvatarDef, colour: Color) -> void:
	var disc: AvatarDisc = get_node(^"%Face") as AvatarDisc
	disc.apply(sender_name, colour, FACE_SIZE)
	disc.apply_face(face)
	var label: Label = get_node(^"%Text") as Label
	label.text = text
	label.theme_type_variation = role


func text_label() -> Label:
	return get_node(^"%Text") as Label

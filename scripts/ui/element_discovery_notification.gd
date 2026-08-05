extends Control
class_name ElementDiscoveryNotification

@onready var icon: TextureRect = $Panel/Icon
@onready var name_label: Label = $Panel/NameLabel
@onready var desc_label: Label = $Panel/DescLabel
@onready var panel: PanelContainer = $Panel
@onready var animation: AnimationPlayer = $AnimationPlayer

func show_notification(element: ElementData.Element) -> void:
	if icon:
		var icon_path = ElementData.get_icon_path(element)
		if icon_path != "" and ResourceLoader.exists(icon_path):
			icon.texture = load(icon_path)
			icon.modulate = ElementData.get_color(element)
		else:
			icon.modulate = ElementData.get_color(element)
			icon.texture = null
	if name_label:
		name_label.text = "Hidden Element Discovered: %s" % ElementData.get_element_name(element)
	if desc_label:
		desc_label.text = ElementData.UNLOCK_CONDITIONS.get(element, "")
	if panel:
		panel.modulate = ElementData.get_color(element)
		panel.modulate.a = 0.0
	if animation:
		animation.play("reveal")
		await animation.animation_finished
	queue_free()

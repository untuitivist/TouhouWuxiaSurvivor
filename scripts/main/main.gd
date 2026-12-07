extends Control

@onready var _subtitle: Label = $CenterContainer/VBox/SubtitleLabel


func _ready() -> void:
	var renderer: String = ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown")
	var platform: String = OS.get_name()
	_subtitle.text = "Stage 0 就绪 · 平台: %s · 渲染器: %s · 纯 GDScript" % [platform, renderer]

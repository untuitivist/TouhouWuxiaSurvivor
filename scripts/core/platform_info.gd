class_name PlatformInfo
extends RefCounted

## Cross-platform runtime queries for Windows, Mobile (Android/iOS), and Web.


static func is_web() -> bool:
	return OS.has_feature("web")


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


static func is_desktop() -> bool:
	return not is_web() and not is_mobile()


static func can_resize_window() -> bool:
	return is_desktop()


static func has_touchscreen() -> bool:
	return DisplayServer.is_touchscreen_available() or is_mobile()


static func get_safe_margins(viewport_size: Vector2) -> Rect2:
	# Returns usable rect in viewport coordinates (falls back gracefully on desktop/web).
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Rect2(Vector2.ZERO, Vector2(1280.0, 720.0))
	if not is_mobile():
		return Rect2(Vector2.ZERO, viewport_size)
	var screen_size := Vector2(DisplayServer.screen_get_size())
	var safe_px := DisplayServer.get_display_safe_area()
	if screen_size.x <= 0.0 or screen_size.y <= 0.0 or safe_px.size.x <= 0 or safe_px.size.y <= 0:
		return Rect2(Vector2.ZERO, viewport_size)
	var sx := viewport_size.x / screen_size.x
	var sy := viewport_size.y / screen_size.y
	return Rect2(
		Vector2(safe_px.position.x * sx, safe_px.position.y * sy),
		Vector2(safe_px.size.x * sx, safe_px.size.y * sy)
	)

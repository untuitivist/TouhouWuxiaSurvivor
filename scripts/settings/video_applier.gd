class_name VideoApplier
extends RefCounted

## Applies resolution, window mode, monitor selection, VSync, and FPS cap across Desktop/Web/Mobile.

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(640, 360),
	Vector2i(960, 540),
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]
const FRAME_LIMITS: Array[int] = [30, 60, 120, 144, 240, 0]


static func normalize_resolution(res: Vector2i) -> Vector2i:
	return res if res in RESOLUTIONS else Vector2i(1280, 720)


static func normalize_fps(val: int) -> int:
	if val in FRAME_LIMITS:
		return val
	var best := 60
	var best_dist := 999999
	for cand in FRAME_LIMITS:
		if cand == 0:
			continue
		var d := absi(cand - val)
		if d < best_dist:
			best_dist = d
			best = cand
	return best


static func normalize_monitor(idx: int) -> int:
	var count := DisplayServer.get_screen_count()
	if count <= 0:
		return 0
	return clampi(idx, 0, count - 1)


static func apply(node: Node, window_mode: int, resolution: Vector2i, vsync: bool, max_fps: int, monitor_index: int) -> int:
	Engine.max_fps = normalize_fps(max_fps)
	var normalized_screen := normalize_monitor(monitor_index)
	if not PlatformInfo.can_resize_window():
		return normalized_screen

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	if node == null or not node.is_inside_tree() or DisplayServer.get_name() == "headless":
		return normalized_screen
	var root := node.get_tree().root
	if root == null:
		return normalized_screen

	root.mode = Window.MODE_WINDOWED
	root.borderless = (window_mode == 1)
	root.min_size = Vector2i(640, 360)
	if root.current_screen != normalized_screen:
		root.current_screen = normalized_screen
	if window_mode == 2:
		root.mode = Window.MODE_FULLSCREEN
		return normalized_screen

	var usable := DisplayServer.screen_get_usable_rect(normalized_screen)
	if window_mode == 1:
		root.size = usable.size
		root.position = usable.position
		root.mode = Window.MODE_MAXIMIZED
		return normalized_screen

	# Windowed mode: reserve OS titlebar & frame insets so the titlebar stays on-screen.
	var deco := root.get_size_with_decorations() - root.size
	var border_w := maxi(deco.x, 16)
	var titlebar_h := maxi(deco.y, 38)
	var max_client := Vector2i(
		maxi(640, usable.size.x - border_w),
		maxi(360, usable.size.y - titlebar_h)
	)
	var target_size := Vector2i(
		mini(resolution.x, max_client.x),
		mini(resolution.y, max_client.y)
	)
	root.size = target_size
	var centered := usable.position + (usable.size - target_size) / 2
	centered.y = maxi(centered.y, usable.position.y + titlebar_h)
	centered.x = maxi(centered.x, usable.position.x + border_w / 2)
	root.position = centered
	return normalized_screen

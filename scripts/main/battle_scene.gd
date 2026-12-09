extends Node2D

## Thin Battle Scene orchestrator wiring:
##   InputRig -> BattleWorld (60Hz simulation) -> BattleView + VfxLayer + BattleHud + CodexBridge.

var world: BattleWorld
var codex_bridge: CodexBridge
var view: BattleView
var vfx: VfxLayer
var hud: BattleHud
var cam: Camera2D

var _paused: bool = false
var _inspecting_tree: bool = false
var _result_shown: bool = false
var _hud_accum: float = 0.0


func _ready() -> void:
	world = BattleWorld.new()
	world.initialize(
		RunSession.hero_id,
		RunSession.stage_id,
		RunSession.run_seed,
		RunSession.difficulty_id,
		RunSession.stage_override
	)

	codex_bridge = CodexBridge.new()
	codex_bridge.bind_to_bus(world.bus)

	view = BattleView.new()
	view.bind_world(world)
	add_child(view)

	vfx = VfxLayer.new()
	vfx.z_index = 15
	vfx.bind_to_bus(world.bus)
	add_child(vfx)

	cam = Camera2D.new()
	cam.enabled = true
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 10.0
	add_child(cam)

	hud = BattleHud.new()
	add_child(hud)
	hud.upgrade_picked.connect(_on_upgrade_picked)
	hud.skill_node_invested.connect(_on_skill_node_invested)
	hud.vital_fallback_picked.connect(_on_vital_fallback_picked)
	hud.upgrade_mode_toggled.connect(_on_upgrade_mode_toggled)
	hud.skill_tree_closed.connect(_on_skill_tree_closed)
	hud.pause_resume_requested.connect(_toggle_pause)
	hud.retry_requested.connect(_on_retry)
	hud.return_title_requested.connect(_on_return_title)
	hud.continue_endless_requested.connect(_on_continue_endless)

	world.bus.level_up_ready.connect(func(lvl: int, choices: Array[Dictionary]) -> void:
		_inspecting_tree = false
		if world.upgrade_mode == "tree" and world.skill_tree.has_tree():
			hud.open_skill_tree(world.skill_tree, false, lvl)
		else:
			hud.open_upgrade_choices(lvl, choices)
	)
	world.bus.ultimate_triggered.connect(func(_id: String, surface: String, _crack: String, accent: Color) -> void:
		hud.show_banner(surface, accent, 1.8)
	)
	world.bus.boss_spawned.connect(func(_bid: String, bname: String) -> void:
		hud.show_banner("守关名宿现身 · %s" % bname, Color(0.95, 0.36, 0.32), 2.8)
	)
	world.bus.boss_phase_broken.connect(func(_bid: String, _phase: int, _lore_id: String) -> void:
		hud.show_banner("墨幕撕裂一瞬——真名乍现！", Color(0.96, 0.25, 0.28), 2.2)
	)
	world.bus.run_ended.connect(_on_run_ended)

	InputRig.pause_requested.connect(_on_pause_requested)
	InputRig.focus_lost_pause_requested.connect(_on_focus_lost_pause)
	InputRig.inspect_requested.connect(_on_inspect_requested)
	InputRig.clear_transient_state()

	hud.update_snapshot(world.get_hud_snapshot())


func _exit_tree() -> void:
	if InputRig.pause_requested.is_connected(_on_pause_requested):
		InputRig.pause_requested.disconnect(_on_pause_requested)
	if InputRig.focus_lost_pause_requested.is_connected(_on_focus_lost_pause):
		InputRig.focus_lost_pause_requested.disconnect(_on_focus_lost_pause)
	if InputRig.inspect_requested.is_connected(_on_inspect_requested):
		InputRig.inspect_requested.disconnect(_on_inspect_requested)


func _physics_process(delta: float) -> void:
	if _paused or _inspecting_tree or _result_shown or world.waiting_for_upgrade:
		return
	if vfx.hitstop_left > 0.0:
		return

	var input_snap := {
		"move": InputRig.get_move_vector(),
		"focus": InputRig.is_focusing(),
		"dash": InputRig.consume_dash_pressed(),
	}
	world.step(delta, input_snap)
	_hud_accum += delta
	if _hud_accum >= 0.066:
		_hud_accum = 0.0
		hud.update_snapshot(world.get_hud_snapshot())


func _process(delta: float) -> void:
	# Render & VFX run at native 240Hz+ with physics interpolation (simulation locked at 60Hz).
	if _paused or _inspecting_tree or _result_shown or world.waiting_for_upgrade:
		return
	vfx.tick_visuals(delta)
	var frac := Engine.get_physics_interpolation_fraction()
	var interp_dt := (frac - 1.0) * (1.0 / 60.0)
	cam.position = world.player_pos + world.player_vel * interp_dt + vfx.get_shake_offset()
	view.refresh_view(frac, delta)


func _on_upgrade_picked(choice: Dictionary) -> void:
	world.apply_upgrade_choice(choice)
	hud.update_snapshot(world.get_hud_snapshot())


func _on_skill_node_invested(node_id: String) -> void:
	if world.invest_skill_node(node_id):
		hud.update_snapshot(world.get_hud_snapshot())
		if world.skill_tree.skill_points <= 0 and not _inspecting_tree:
			hud.close_skill_tree()
		else:
			hud.refresh_skill_tree()


func _on_vital_fallback_picked() -> void:
	world.apply_vital_fallback()
	hud.update_snapshot(world.get_hud_snapshot())
	if world.skill_tree.skill_points <= 0 and not _inspecting_tree:
		hud.close_skill_tree()
	else:
		hud.refresh_skill_tree()


func _on_upgrade_mode_toggled() -> void:
	if world.upgrade_mode == "tree":
		world.upgrade_mode = "draft3"
		world.pending_choices = UpgradeRoller.roll_choices(world, 3)
		hud.open_upgrade_choices(0, world.pending_choices)
	else:
		world.upgrade_mode = "tree"
		hud.open_skill_tree(world.skill_tree, false, 0)


func _on_skill_tree_closed() -> void:
	_inspecting_tree = false


func _on_inspect_requested() -> void:
	if _paused or _result_shown or world.waiting_for_upgrade:
		return
	if not world.skill_tree.has_tree():
		return
	if _inspecting_tree:
		_inspecting_tree = false
		hud.close_skill_tree()
	else:
		_inspecting_tree = true
		hud.open_skill_tree(world.skill_tree, true, 0)


func _on_pause_requested() -> void:
	if world.waiting_for_upgrade or _result_shown:
		return
	if _inspecting_tree:
		_inspecting_tree = false
		hud.close_skill_tree()
		return
	_toggle_pause()


func _on_focus_lost_pause() -> void:
	if not _paused and not world.waiting_for_upgrade and not _result_shown:
		_toggle_pause()


func _toggle_pause() -> void:
	_paused = not _paused
	hud.set_pause_visible(_paused)


func _on_run_ended(victory: bool, summary: Dictionary) -> void:
	RunSession.last_run_summary = summary
	_result_shown = true
	hud.open_result(victory, summary)


func _on_continue_endless() -> void:
	_result_shown = false


func _on_retry() -> void:
	get_tree().reload_current_scene()


func _on_return_title() -> void:
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")

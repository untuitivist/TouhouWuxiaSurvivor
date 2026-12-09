class_name CodexAnimStage
extends PanelContainer

## Interactive "演武小窗" animation & danmaku showcase for "残卷录" detail pages.
## Strictly decoupled from BattleWorld: reads animation strips from
## `assets/sprites/codex_anims_manifest.json` and attack/bullet presets from `GameData`.
## Pause-safe (PROCESS_MODE_ALWAYS) so animations play smoothly when Codex is opened mid-battle.

const MANIFEST_PATH := "res://assets/sprites/codex_anims_manifest.json"
const STAGE_HEIGHT := 148.0

static var _manifest_cache: Dictionary = {}
static var _manifest_loaded: bool = false

var _entry: Dictionary = {}
var _entry_id: String = ""
var _is_hero: bool = false
var _is_boss_or_elite: bool = false
var _accent: Color = Color(0.45, 0.78, 0.68, 1.0)

var _states_meta: Dictionary = {} # state_key -> {tex, frames, fw, fh, pivot_x, pivot_y}
var _fallback_tex: Texture2D = null
var _bullet_texs: Dictionary = {} # shape_id -> Texture2D

var _state_defs: Array[Dictionary] = []
var _active_state: String = "idle"
var _focus_mode: bool = false

var _attack_variants: Array[Dictionary] = []
var _active_variant_idx: int = 0

var _state_buttons: Dictionary = {} # state_id -> Button
var _focus_btn: Button = null
var _variant_row: HFlowContainer = null
var _variant_buttons: Array[Button] = []
var _caption_label: Label = null
var _canvas: _StageCanvas = null

# Live mini-sandbox simulation state
var _sim_time: float = 0.0
var _state_time: float = 0.0
var _fire_cd: float = 0.0
var _spiral_angle: float = 0.0
var _actor_pos: Vector2 = Vector2.ZERO
var _actor_facing: float = 1.0
var _projectiles: Array[Dictionary] = [] # {pos, vel, radius, color, kind, age, max_age}
var _fx_items: Array[Dictionary] = []    # {kind, pos, angle, radius, color, age, max_age, extra}
var _ghosts: Array[Dictionary] = []      # {pos, facing, state, frame, age, max_age}


static func can_display(entry: Dictionary) -> bool:
	var cat := str(entry.get("category", ""))
	return cat == CodexCatalog.CAT_HERO or cat == CodexCatalog.CAT_ENEMY


static func create(entry: Dictionary) -> CodexAnimStage:
	var stage := CodexAnimStage.new()
	stage.setup(entry)
	return stage


static func _ensure_manifest() -> void:
	if _manifest_loaded:
		return
	_manifest_loaded = true
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return
	var j := JSON.new()
	if j.parse(f.get_as_text()) == OK and j.data is Dictionary:
		_manifest_cache = j.data as Dictionary
	f.close()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)


func setup(entry: Dictionary) -> void:
	_ensure_manifest()
	_entry = entry
	_entry_id = str(entry.get("id", ""))
	_is_hero = str(entry.get("category", "")) == CodexCatalog.CAT_HERO
	var sub_id := str(entry.get("subcategory", ""))
	var en_kind := str(GameData.get_enemy(_entry_id).get("kind", ""))
	_is_boss_or_elite = (not _is_hero) and (
		_entry_id.begins_with("boss_")
		or _entry_id == "enemy_cirno"
		or en_kind in ["boss", "miniboss", "elite"]
		or sub_id in ["boss", "elite", "miniboss"]
	)

	var acc_hex := str(entry.get("accent", ""))
	if acc_hex == "":
		var ch := GameData.get_character(_entry_id)
		acc_hex = str(ch.get("accent", ""))
	if acc_hex == "":
		var en := GameData.get_enemy(_entry_id)
		acc_hex = str(en.get("accent", ""))
	_accent = Color.html(acc_hex) if Color.html_is_valid(acc_hex) else (
		Color(0.45, 0.78, 0.68) if _is_hero else Color(0.86, 0.44, 0.36)
	)

	_bullet_texs = {
		"orb": ArtResolver.load_texture("res://assets/sprites/bullet_orb_white.png"),
		"big_orb": ArtResolver.load_texture("res://assets/sprites/bullet_big_orb_white.png"),
		"blade": ArtResolver.load_texture("res://assets/sprites/bullet_blade_white.png"),
		"kunai": ArtResolver.load_texture("res://assets/sprites/bullet_kunai_white.png"),
		"knife": ArtResolver.load_texture("res://assets/sprites/bullet_knife_white.png"),
		"scale": ArtResolver.load_texture("res://assets/sprites/bullet_scale_white.png"),
		"rice": ArtResolver.load_texture("res://assets/sprites/bullet_rice_white.png"),
		"butterfly": ArtResolver.load_texture("res://assets/sprites/bullet_butterfly_white.png"),
		"star": ArtResolver.load_texture("res://assets/sprites/bullet_star_white.png"),
		"reimu_ofuda": ArtResolver.load_texture("res://assets/sprites/heroes/reimu_ofuda.png"),
		"reimu_yinyang": ArtResolver.load_texture("res://assets/sprites/heroes/reimu_yinyang.png"),
		"reimu_barrier": ArtResolver.load_texture("res://assets/sprites/heroes/reimu_barrier.png"),
		"youmu_wave": ArtResolver.load_texture("res://assets/sprites/heroes/youmu_sword_wave.png"),
		"youmu_myon": ArtResolver.load_texture("res://assets/sprites/heroes/youmu_myon.png"),
	}
	_load_sprite_states()
	_build_attack_variants()
	_build_state_defs()
	_build_ui()
	_set_state("idle")


func _load_sprite_states() -> void:
	_states_meta.clear()
	_fallback_tex = CodexCatalog.get_preview_texture(_entry)
	var m_entry: Dictionary = _manifest_cache.get(_entry_id, {}) as Dictionary
	var raw_states: Dictionary = m_entry.get("states", {}) as Dictionary
	for sk in raw_states.keys():
		var info := raw_states[sk] as Dictionary
		var tex := ArtResolver.load_texture(str(info.get("strip", "")))
		if tex == null:
			continue
		_states_meta[str(sk)] = {
			"tex": tex,
			"frames": maxi(1, int(info.get("frames", 1))),
			"fw": maxi(1, int(info.get("frame_w", tex.get_width()))),
			"fh": maxi(1, int(info.get("frame_h", tex.get_height()))),
			"pivot_x": float(info.get("pivot_x", float(info.get("frame_w", tex.get_width())) * 0.5)),
			"pivot_y": float(info.get("pivot_y", float(info.get("frame_h", tex.get_height())) * 0.56)),
		}


func _build_state_defs() -> void:
	_state_defs.clear()
	if _is_hero:
		_state_defs = [
			{"id": "idle", "label": "待机"},
			{"id": "walk", "label": "移动"},
			{"id": "dash", "label": "轻功"},
			{"id": "attack", "label": "攻击"},
			{"id": "spell", "label": "绝学"},
			{"id": "hit", "label": "受击"},
			{"id": "death", "label": "败退"},
		]
	else:
		_state_defs = [
			{"id": "idle", "label": "待机"},
			{"id": "walk", "label": "移动"},
			{"id": "attack", "label": "攻击"},
		]
		if _is_boss_or_elite:
			_state_defs.append({"id": "spell", "label": "符卡"})
		_state_defs.append({"id": "hit", "label": "受击"})
		_state_defs.append({"id": "death", "label": "消散"})


func _character_bullet_profile() -> Dictionary:
	# Canonical per-character bullet shapes & spell choreography (Sakuya keeps knives!)
	match _entry_id:
		"hero_youmu", "boss_youmu":
			return {"primary": "youmu_wave", "spell": "youmu_wave", "spell_style": "sword_cross", "palette": [Color.html("#7FE0C6"), Color.html("#E6F8F2")]}
		"hero_reimu", "boss_reimu":
			return {"primary": "reimu_ofuda", "spell": "big_orb", "spell_style": "dream_seal", "palette": [Color.html("#E64B42"), Color.html("#F2A65A"), Color.html("#7CC7E8"), Color.html("#C57BE8")]}
		"hero_marisa":
			return {"primary": "star", "spell": "star", "spell_style": "star_spark", "palette": [Color.html("#FFD54F"), Color.html("#64D2FF"), Color.html("#FF70A6")]}
		"hero_sakuya":
			return {"primary": "knife", "spell": "knife", "spell_style": "radial", "palette": [Color.html("#9AD8FF"), Color.html("#E8F2FF")]}
		"hero_alice":
			return {"primary": "rice", "spell": "orb", "spell_style": "radial", "palette": [Color.html("#6CA8FF"), Color.html("#F5C85B"), Color.html("#E86B8A")]}
		"hero_koishi":
			return {"primary": "star", "spell": "star", "spell_style": "radial", "palette": [Color.html("#68D8A0"), Color.html("#F07898")]}
		"hero_mokou":
			return {"primary": "rice", "spell": "big_orb", "spell_style": "phoenix", "palette": [Color.html("#FF5232"), Color.html("#FFB84D")]}
		"hero_meiling":
			return {"primary": "scale", "spell": "scale", "spell_style": "rainbow", "palette": [Color.html("#FF5A5A"), Color.html("#FFB84D"), Color.html("#5CE08A"), Color.html("#5CC8FF"), Color.html("#B87CFF")]}
		"hero_reisen":
			return {"primary": "rice", "spell": "rice", "spell_style": "radial", "palette": [Color.html("#E84A6A"), Color.html("#B87CFF")]}
		"hero_aya":
			return {"primary": "scale", "spell": "scale", "spell_style": "wind_slash", "palette": [Color.html("#8CE6D0"), Color.html("#F0F6F5")]}
		"hero_sanae":
			return {"primary": "kunai", "spell": "star", "spell_style": "radial", "palette": [Color.html("#62D69A"), Color.html("#7CC7FF")]}
		"enemy_cirno":
			return {"primary": "blade", "spell": "blade", "spell_style": "radial", "palette": [Color.html("#6CD4FF"), Color.html("#B8ECFF")]}
		"enemy_ice_fairy":
			return {"primary": "blade", "spell": "orb", "spell_style": "radial", "palette": [Color.html("#7CC7E8"), Color.html("#CBEFFF")]}
		"enemy_lantern_spirit":
			return {"primary": "orb", "spell": "orb", "spell_style": "radial", "palette": [Color.html("#F29D4B"), Color.html("#FFE082")]}
		"boss_yuyuko":
			return {"primary": "butterfly", "spell": "butterfly", "spell_style": "butterfly_dance", "palette": [Color.html("#FF9EC4"), Color.html("#88D4FF")]}
		"boss_yukari":
			return {"primary": "butterfly", "spell": "butterfly", "spell_style": "butterfly_dance", "palette": [Color.html("#C57BFF"), Color.html("#FFD54F")]}
		"boss_remilia", "boss_flandre":
			return {"primary": "big_orb", "spell": "big_orb", "spell_style": "crimson_burst", "palette": [Color.html("#E63232"), Color.html("#FF8080")]}
		"boss_patchouli":
			return {"primary": "orb", "spell": "big_orb", "spell_style": "rainbow", "palette": [Color.html("#FF5A5A"), Color.html("#5CC8FF"), Color.html("#5CE08A"), Color.html("#FFD54F"), Color.html("#C57BFF")]}
		"boss_eirin", "boss_kaguya":
			return {"primary": "rice", "spell": "big_orb", "spell_style": "rainbow", "palette": [Color.html("#7CC7FF"), Color.html("#FF7AA2"), Color.html("#FFD54F")]}
		"boss_satori":
			return {"primary": "orb", "spell": "star", "spell_style": "radial", "palette": [Color.html("#E874B8"), Color.html("#7CC7FF")]}
		"boss_clownpiece":
			return {"primary": "star", "spell": "big_orb", "spell_style": "radial", "palette": [Color.html("#FF4D4D"), Color.html("#58A8FF"), Color.html("#FFF2CC")]}
		"enemy_larva":
			return {"primary": "butterfly", "spell": "butterfly", "spell_style": "radial", "palette": [Color.html("#9CE062"), Color.html("#FFE066")]}
		"enemy_sunny_milk":
			return {"primary": "star", "spell": "orb", "spell_style": "radial", "palette": [Color.html("#FFB84D"), Color.html("#FFF0A0")]}
		"enemy_luna_child":
			return {"primary": "orb", "spell": "orb", "spell_style": "radial", "palette": [Color.html("#FFE89A"), Color.html("#E6ECFF")]}
		"enemy_star_sapphire":
			return {"primary": "star", "spell": "star", "spell_style": "radial", "palette": [Color.html("#6CA8FF"), Color.html("#A8D8FF")]}
		_:
			return {"primary": "blade" if _is_hero else "orb", "spell": "orb", "spell_style": "radial", "palette": [_accent, _accent.lightened(0.22)]}


func _build_attack_variants() -> void:
	_attack_variants.clear()
	_active_variant_idx = 0
	var prof := _character_bullet_profile()
	var bshape := str(prof.get("primary", "orb"))
	if _is_hero:
		# Pull authentic owned techniques directly from GameData
		for t in GameData.get_all_techniques():
			if str(t.get("owner", "")) == _entry_id:
				var tid := str(t.get("id", ""))
				var col_hex := str(t.get("accent", ""))
				var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else _accent
				_attack_variants.append({
					"id": tid,
					"label": str(t.get("name", tid)),
					"pattern": _tech_to_preview_pattern(tid),
					"shape": bshape,
					"color": col,
					"anim": "attack" if ("louguan" in tid or "hakurou" in tid) else "shot",
				})
		if _attack_variants.is_empty():
			# Unimplemented roster heroes preview their own signature Touhou bullet shapes & patterns
			match _entry_id:
				"hero_marisa":
					_attack_variants = [
						{"id": "marisa_star", "label": "星屑散弹", "pattern": "fan_spread", "shape": "star", "color": Color.html("#FFD54F"), "anim": "shot"},
						{"id": "marisa_laser", "label": "星光魔炮", "pattern": "ink_line", "shape": "big_orb", "color": Color.html("#FFE082"), "anim": "attack"},
					]
				"hero_sakuya":
					_attack_variants = [
						{"id": "sakuya_fan", "label": "银刃飞刀", "pattern": "fan_spread", "shape": "knife", "color": Color.html("#9AD8FF"), "anim": "shot"},
						{"id": "sakuya_ring", "label": "时停环刀", "pattern": "ring_burst", "shape": "knife", "color": Color.html("#D6ECFF"), "anim": "attack"},
					]
				"hero_aya":
					_attack_variants = [
						{"id": "aya_wind", "label": "疾风羽刃", "pattern": "fan_spread", "shape": "scale", "color": Color.html("#8CE6D0"), "anim": "shot"},
						{"id": "aya_gust", "label": "突风贯斩", "pattern": "ink_line", "shape": "scale", "color": Color.html("#D6F8EE"), "anim": "attack"},
					]
				"hero_sanae":
					_attack_variants = [
						{"id": "sanae_ofuda", "label": "风祝御札", "pattern": "ofuda_burst", "shape": "kunai", "color": Color.html("#62D69A"), "anim": "shot"},
						{"id": "sanae_star", "label": "奇迹星弹", "pattern": "ring_burst", "shape": "star", "color": Color.html("#7CC7FF"), "anim": "attack"},
					]
				"hero_mokou":
					_attack_variants = [
						{"id": "mokou_feather", "label": "不死火羽", "pattern": "fan_spread", "shape": "rice", "color": Color.html("#FF6B3D"), "anim": "shot"},
						{"id": "mokou_orb", "label": "爆炎火球", "pattern": "aimed_single", "shape": "big_orb", "color": Color.html("#FFB84D"), "anim": "attack"},
					]
				_:
					var pal: Array = prof.get("palette", [_accent]) as Array
					var c0: Color = pal[0] as Color if not pal.is_empty() else _accent
					_attack_variants = [
						{"id": "sig_shot", "label": "招牌弹幕", "pattern": "fan_spread", "shape": bshape, "color": c0, "anim": "shot"},
						{"id": "sig_ring", "label": "周身护弹", "pattern": "ring_burst", "shape": str(prof.get("spell", bshape)), "color": c0.lightened(0.15), "anim": "attack"},
					]
	else:
		var en := GameData.get_enemy(_entry_id)
		if not en.is_empty():
			var pid := str(en.get("pattern_id", "aimed_single"))
			var pp: Dictionary = en.get("pattern_params", {}) as Dictionary
			var col_hex := str(pp.get("color", en.get("accent", "")))
			var col := Color.html(col_hex) if Color.html_is_valid(col_hex) else _accent
			_attack_variants.append({
				"id": pid,
				"label": _pattern_label(pid),
				"pattern": pid,
				"shape": bshape,
				"params": pp,
				"color": col,
				"anim": "shot",
			})
			var alt := _secondary_enemy_pattern(pid)
			_attack_variants.append({
				"id": alt,
				"label": _pattern_label(alt),
				"pattern": alt,
				"shape": "orb" if bshape != "orb" else str(prof.get("spell", "orb")),
				"params": pp,
				"color": col.lightened(0.18),
				"anim": "attack",
			})
		else:
			var pal: Array = prof.get("palette", [_accent]) as Array
			var c0: Color = pal[0] as Color if not pal.is_empty() else _accent
			var p1 := "spiral_stream" if _is_boss_or_elite else "fan_spread"
			var p2 := "ring_burst" if _is_boss_or_elite else "aimed_single"
			_attack_variants = [
				{"id": p1, "label": _pattern_label(p1), "pattern": p1, "shape": bshape, "params": {}, "color": c0, "anim": "shot"},
				{"id": p2, "label": _pattern_label(p2), "pattern": p2, "shape": str(prof.get("spell", bshape)), "params": {}, "color": c0.lightened(0.18), "anim": "attack"},
			]


static func _tech_to_preview_pattern(tid: String) -> String:
	match tid:
		"tech_youmu_louguan": return "slash_arc"
		"tech_youmu_hakurou": return "ink_line"
		"tech_youmu_myon": return "myon_orbit"
		"tech_reimu_ofuda": return "ofuda_burst"
		"tech_reimu_yinyang": return "yinyang_orbit"
		"tech_reimu_barrier": return "barrier_ring"
		_: return "hero_fan_knife"


static func _pattern_label(pid: String) -> String:
	match pid:
		"aimed_single": return "自机狙弹"
		"fan_spread": return "扇形散弹"
		"ring_burst": return "周身环弹"
		"spiral_stream": return "回旋弹幕"
		_: return "常规弹幕"


static func _secondary_enemy_pattern(primary: String) -> String:
	match primary:
		"aimed_single": return "fan_spread"
		"fan_spread": return "ring_burst"
		"ring_burst": return "fan_spread"
		"spiral_stream": return "ring_burst"
		_: return "aimed_single"


func _build_ui() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.87, 0.77, 0.92)
	sb.border_color = Color(0.48, 0.38, 0.28, 0.78)
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	add_theme_stylebox_override("panel", sb)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	add_child(root_v)

	# Title strip: "演武小窗" + live caption + Focus toggle (for heroes)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root_v.add_child(header)

	var tag := Label.new()
	tag.text = "演武小窗 · 侠客身法" if _is_hero else "演武小窗 · 异妖弹幕"
	InkTheme.apply_pixel_font(tag, 12)
	tag.add_theme_color_override("font_color", InkTheme.BOOK_VERMILION)
	header.add_child(tag)

	_caption_label = Label.new()
	_caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_caption_label.clip_text = true
	InkTheme.apply_pixel_font(_caption_label, 12)
	_caption_label.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
	header.add_child(_caption_label)

	if _is_hero:
		_focus_btn = _make_chip_btn("凝神", false)
		_focus_btn.pressed.connect(func() -> void:
			_focus_mode = not _focus_mode
			_refresh_button_styles()
		)
		header.add_child(_focus_btn)

	# Dark night-bamboo interactive canvas stage
	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.custom_minimum_size = Vector2(0, STAGE_HEIGHT)
	stage_frame.clip_contents = true
	var sfb := StyleBoxFlat.new()
	sfb.bg_color = Color(0.055, 0.082, 0.114, 1.0)
	sfb.border_color = Color(0.32, 0.24, 0.18, 0.9)
	sfb.set_border_width_all(2)
	stage_frame.add_theme_stylebox_override("panel", sfb)
	root_v.add_child(stage_frame)

	_canvas = _StageCanvas.new()
	_canvas.owner_stage = self
	_canvas.clip_contents = true
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_child(_canvas)

	# State selector bar
	var state_bar := HFlowContainer.new()
	state_bar.add_theme_constant_override("h_separation", 4)
	state_bar.add_theme_constant_override("v_separation", 4)
	root_v.add_child(state_bar)

	_state_buttons.clear()
	for sdef in _state_defs:
		var sid := str(sdef["id"])
		var btn := _make_chip_btn(str(sdef["label"]), sid == _active_state)
		btn.pressed.connect(func() -> void: _set_state(sid))
		state_bar.add_child(btn)
		_state_buttons[sid] = btn

	# Variant switcher bar (visible during Attack mode when multiple techniques/bullet patterns exist)
	_variant_row = HFlowContainer.new()
	_variant_row.add_theme_constant_override("h_separation", 4)
	_variant_row.add_theme_constant_override("v_separation", 4)
	root_v.add_child(_variant_row)
	_rebuild_variant_buttons()


func _make_chip_btn(txt: String, active: bool) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, 24)
	btn.focus_mode = Control.FOCUS_NONE
	InkTheme.apply_pixel_font(btn, 12)
	_style_chip_btn(btn, active)
	return btn


func _style_chip_btn(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.70, 0.22, 0.18, 0.92) if active else Color(0.86, 0.80, 0.69, 0.95)
	sb.border_color = InkTheme.BOOK_VERMILION if active else Color(0.50, 0.40, 0.30, 0.78)
	sb.set_border_width_all(1)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	btn.add_theme_stylebox_override("normal", sb)
	var hsb := sb.duplicate() as StyleBoxFlat
	hsb.bg_color = sb.bg_color.lightened(0.08)
	btn.add_theme_stylebox_override("hover", hsb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88, 1.0) if active else InkTheme.BOOK_INK)
	btn.add_theme_color_override("font_hover_color", Color(0.98, 0.95, 0.88, 1.0) if active else InkTheme.BOOK_INK)


func _rebuild_variant_buttons() -> void:
	for c in _variant_row.get_children():
		c.queue_free()
	_variant_buttons.clear()
	if _attack_variants.size() <= 1:
		_variant_row.visible = false
		return
	var lbl := Label.new()
	lbl.text = "招式：" if _is_hero else "弹型："
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	InkTheme.apply_pixel_font(lbl, 12)
	lbl.add_theme_color_override("font_color", InkTheme.BOOK_MUTED)
	_variant_row.add_child(lbl)

	for i in _attack_variants.size():
		var v: Dictionary = _attack_variants[i]
		var btn := _make_chip_btn(str(v.get("label", "")), i == _active_variant_idx)
		var idx := i
		btn.pressed.connect(func() -> void:
			_active_variant_idx = idx
			_fire_cd = 0.0
			_projectiles.clear()
			_fx_items.clear()
			_refresh_button_styles()
		)
		_variant_row.add_child(btn)
		_variant_buttons.append(btn)


func _stage_center() -> Vector2:
	if _canvas != null and _canvas.size.x > 10.0 and _canvas.size.y > 10.0:
		return _canvas.size * 0.5
	return Vector2(210.0, STAGE_HEIGHT * 0.5)


func _set_state(state_id: String) -> void:
	_active_state = state_id
	_state_time = 0.0
	_fire_cd = 0.0
	_projectiles.clear()
	_fx_items.clear()
	_ghosts.clear()
	_actor_facing = 1.0
	if _actor_pos == Vector2.ZERO:
		_actor_pos = _stage_center()
	_refresh_button_styles()
	if state_id == "death":
		_spawn_death_burst()
	elif state_id == "hit":
		_spawn_hit_sparks()
	elif state_id == "spell":
		_spawn_spell_wave()
	if _canvas != null:
		_canvas.queue_redraw()


func _refresh_button_styles() -> void:
	for sid in _state_buttons.keys():
		_style_chip_btn(_state_buttons[sid] as Button, str(sid) == _active_state)
	if _focus_btn != null:
		_style_chip_btn(_focus_btn, _focus_mode)
	_variant_row.visible = (_active_state == "attack" and _attack_variants.size() > 1)
	for i in _variant_buttons.size():
		_style_chip_btn(_variant_buttons[i], i == _active_variant_idx)
	if _caption_label != null:
		match _active_state:
			"idle": _caption_label.text = "凝神判定点开启" if _focus_mode else "静息调息"
			"walk": _caption_label.text = "步法游走"
			"dash": _caption_label.text = "轻功残影疾进"
			"attack":
				var v := _current_variant()
				_caption_label.text = str(v.get("label", "招式演示"))
			"spell": _caption_label.text = "绝学符卡展开"
			"hit": _caption_label.text = "受创顿挫与无敌闪烁"
			"death": _caption_label.text = "力竭败退" if _is_hero else "形销化灵"


func _current_variant() -> Dictionary:
	if _attack_variants.is_empty():
		return {}
	return _attack_variants[clampi(_active_variant_idx, 0, _attack_variants.size() - 1)]


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var dt := minf(delta, 0.05)
	_sim_time += dt
	_state_time += dt

	var sz := _canvas.size if _canvas != null else Vector2(360.0, STAGE_HEIGHT)
	var center := sz * 0.5
	if center.x < 10.0:
		center = Vector2(180.0, STAGE_HEIGHT * 0.5)

	# 1. Update actor position & facing per state
	match _active_state:
		"idle":
			_actor_pos = center + Vector2(0.0, sin(_sim_time * 3.0) * 2.0)
			_actor_facing = 1.0
		"walk":
			var amp := minf(84.0, sz.x * 0.25)
			var spd := 0.9 if _focus_mode else 1.75
			var phase := _state_time * spd
			var nx := center.x + sin(phase) * amp
			var vx := cos(phase)
			_actor_facing = 1.0 if vx >= 0.0 else -1.0
			_actor_pos = Vector2(nx, center.y + sin(phase * 2.0) * 6.0)
		"dash":
			var cycle := fmod(_state_time, 1.35)
			var span := minf(110.0, sz.x * 0.30)
			var t := clampf(cycle / 0.42, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			_actor_facing = 1.0
			_actor_pos = Vector2(center.x - span * 0.65 + ease_t * span * 1.35, center.y)
			if cycle < 0.42 and fmod(_state_time, 0.065) < dt:
				_ghosts.append({
					"pos": _actor_pos,
					"facing": _actor_facing,
					"state": "dash",
					"age": 0.0,
					"max_age": 0.28,
				})
		"attack":
			_actor_facing = 1.0
			_actor_pos = Vector2(center.x - minf(68.0, sz.x * 0.20), center.y)
			_fire_cd -= dt
			if _fire_cd <= 0.0:
				_fire_attack_demo(center)
		"spell":
			_actor_facing = 1.0
			_actor_pos = center + Vector2(0.0, sin(_sim_time * 5.0) * 3.0)
			_fire_cd -= dt
			if _fire_cd <= 0.0:
				_spawn_spell_wave()
				_fire_cd = 0.85
		"hit":
			var cycle := fmod(_state_time, 1.15)
			var recoil := exp(-cycle * 7.5) * 16.0
			_actor_facing = 1.0
			_actor_pos = center + Vector2(-recoil, 0.0)
			if cycle < dt * 1.5 and _state_time > 0.2:
				_spawn_hit_sparks()
		"death":
			var cycle := fmod(_state_time, 1.9)
			_actor_facing = 1.0
			_actor_pos = center + Vector2(-minf(18.0, cycle * 16.0), minf(12.0, cycle * 10.0))
			if cycle < dt * 1.5 and _state_time > 0.2:
				_spawn_death_burst()

	# 2. Step projectiles
	var pi := _projectiles.size() - 1
	while pi >= 0:
		var pr: Dictionary = _projectiles[pi]
		pr["age"] = float(pr["age"]) + dt
		pr["pos"] = (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * dt
		if float(pr["age"]) >= float(pr["max_age"]):
			_projectiles.remove_at(pi)
		pi -= 1

	# 3. Step VFX items
	var fi := _fx_items.size() - 1
	while fi >= 0:
		var fx: Dictionary = _fx_items[fi]
		fx["age"] = float(fx["age"]) + dt
		if float(fx["age"]) >= float(fx["max_age"]):
			_fx_items.remove_at(fi)
		fi -= 1

	# 4. Step dash afterimages
	var gi := _ghosts.size() - 1
	while gi >= 0:
		var gh: Dictionary = _ghosts[gi]
		gh["age"] = float(gh["age"]) + dt
		if float(gh["age"]) >= float(gh["max_age"]):
			_ghosts.remove_at(gi)
		gi -= 1

	if _canvas != null:
		_canvas.queue_redraw()


func _fire_attack_demo(center: Vector2) -> void:
	var v := _current_variant()
	var pat := str(v.get("pattern", "aimed_single"))
	var shape := str(v.get("shape", "orb"))
	var col: Color = v.get("color", _accent) as Color
	var origin := _actor_pos + Vector2(14.0, -4.0)
	match pat:
		"slash_arc":
			_fx_items.append({
				"kind": "slash",
				"pos": _actor_pos + Vector2(10.0, 0.0),
				"radius": 52.0,
				"color": col,
				"age": 0.0,
				"max_age": 0.32,
			})
			_projectiles.append({
				"pos": origin + Vector2(18.0, 0.0),
				"vel": Vector2(215.0, 0.0),
				"radius": 8.0,
				"color": col,
				"kind": shape,
				"age": 0.0,
				"max_age": 1.1,
			})
			_fire_cd = 0.72
		"ink_line":
			_fx_items.append({
				"kind": "ink_line",
				"pos": _actor_pos + Vector2(10.0, 0.0),
				"end": _actor_pos + Vector2(165.0, 0.0),
				"color": col,
				"age": 0.0,
				"max_age": 0.55,
			})
			_fire_cd = 0.95
		"myon_orbit":
			_fx_items.append({
				"kind": "myon",
				"pos": _actor_pos + Vector2(44.0, -14.0),
				"radius": 24.0,
				"color": col,
				"age": 0.0,
				"max_age": 0.62,
			})
			_projectiles.append({
				"pos": _actor_pos + Vector2(44.0, -14.0),
				"vel": Vector2(190.0, 10.0),
				"radius": 9.5,
				"color": Color.WHITE,
				"kind": shape,
				"age": 0.0,
				"max_age": 1.0,
			})
			_fire_cd = 0.65
		"ofuda_burst":
			var spread := 0.08 if _focus_mode else 0.24
			for k in [-1, 0, 1]:
				var dir := Vector2.from_angle(float(k) * spread)
				_projectiles.append({
					"pos": origin,
					"vel": dir * 230.0,
					"radius": 7.5,
					"color": col,
					"kind": shape,
					"age": 0.0,
					"max_age": 1.1,
				})
			_fire_cd = 0.42
		"yinyang_orbit":
			_fx_items.append({
				"kind": "yinyang",
				"pos": _actor_pos,
				"radius": 44.0 if not _focus_mode else 28.0,
				"color": col,
				"age": 0.0,
				"max_age": 1.2,
			})
			_fire_cd = 1.15
		"barrier_ring":
			_fx_items.append({
				"kind": "barrier",
				"pos": center + Vector2(42.0, 0.0),
				"radius": 46.0,
				"color": col,
				"age": 0.0,
				"max_age": 0.95,
			})
			_fire_cd = 1.0
		"hero_fan_knife":
			for k in [-1, 0, 1]:
				var dir := Vector2.from_angle(float(k) * 0.20)
				_projectiles.append({
					"pos": origin,
					"vel": dir * 210.0,
					"radius": 7.5,
					"color": col,
					"kind": shape,
					"age": 0.0,
					"max_age": 1.1,
				})
			_fire_cd = 0.55
		"aimed_single":
			_projectiles.append({
				"pos": origin,
				"vel": Vector2(155.0, 0.0),
				"radius": 9.5 if shape == "big_orb" else 7.5,
				"color": col,
				"kind": shape,
				"age": 0.0,
				"max_age": 1.4,
			})
			_fire_cd = 0.58
		"fan_spread":
			var cnt := 5 if (_is_boss_or_elite or _is_hero) else 3
			var half_span := 0.50 if cnt >= 5 else 0.34
			for i in cnt:
				var frac := (float(i) / float(maxi(1, cnt - 1))) * 2.0 - 1.0
				var dir := Vector2.from_angle(frac * half_span)
				_projectiles.append({
					"pos": origin,
					"vel": dir * 155.0,
					"radius": 8.0 if shape in ["star", "butterfly", "knife", "big_orb"] else 7.0,
					"color": col,
					"kind": shape,
					"age": 0.0,
					"max_age": 1.4,
				})
			_fire_cd = 0.78
		"ring_burst":
			var cnt := 12
			for i in cnt:
				var ang := TAU * float(i) / float(cnt) + _spiral_angle
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 110.0,
					"radius": 8.0 if shape in ["star", "butterfly", "knife", "big_orb"] else 6.8,
					"color": col,
					"kind": shape,
					"age": 0.0,
					"max_age": 1.35,
				})
			_spiral_angle += 0.25
			_fire_cd = 0.92
		"spiral_stream":
			var arms := 6
			for i in arms:
				var ang := _spiral_angle + TAU * float(i) / float(arms)
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 115.0,
					"radius": 8.0 if shape in ["star", "butterfly", "knife", "big_orb"] else 6.8,
					"color": col,
					"kind": shape,
					"age": 0.0,
					"max_age": 1.35,
				})
			_spiral_angle += 0.32
			_fire_cd = 0.36
		_:
			_fire_cd = 0.8


func _spawn_spell_wave() -> void:
	var prof := _character_bullet_profile()
	var spell_shape := str(prof.get("spell", "orb"))
	var style := str(prof.get("spell_style", "radial"))
	var pal: Array = prof.get("palette", [_accent, _accent.lightened(0.25)]) as Array
	if pal.is_empty():
		pal = [_accent]

	_fx_items.append({
		"kind": "ring",
		"pos": _actor_pos,
		"radius": 62.0,
		"color": pal[0] as Color,
		"age": 0.0,
		"max_age": 0.65,
	})

	match style:
		"sword_cross":
			# Youmu "永劫无间斩": criss-cross ink blade slashes + radial sword-qi blades!
			for k in 3:
				var ang := _spiral_angle + float(k) * (PI / 3.0)
				var d := Vector2.from_angle(ang) * 76.0
				_fx_items.append({
					"kind": "ink_line",
					"pos": _actor_pos - d,
					"end": _actor_pos + d,
					"color": pal[k % pal.size()] as Color,
					"age": 0.0,
					"max_age": 0.48,
				})
			for i in 8:
				var ang := _spiral_angle + TAU * float(i) / 8.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 145.0,
					"radius": 11.0,
					"color": Color.WHITE,
					"kind": "youmu_wave",
					"age": 0.0,
					"max_age": 1.15,
				})
		"dream_seal":
			# Reimu "梦想封印": giant multi-colored glowing orbs + authentic TH10.5 red-white Ofuda talismans!
			for i in 7:
				var ang := _spiral_angle + TAU * float(i) / 7.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 105.0,
					"radius": 10.5,
					"color": pal[i % pal.size()] as Color,
					"kind": "big_orb",
					"age": 0.0,
					"max_age": 1.35,
				})
			for i in 7:
				var ang := _spiral_angle + TAU * (float(i) + 0.5) / 7.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 160.0,
					"radius": 10.0,
					"color": Color.WHITE,
					"kind": "reimu_ofuda",
					"age": 0.0,
					"max_age": 1.1,
				})
		"star_spark":
			# Marisa: colorful Master Spark starlight burst + blazing core beam!
			_fx_items.append({
				"kind": "ink_line",
				"pos": _actor_pos + Vector2(8.0, 0.0),
				"end": _actor_pos + Vector2(160.0, 0.0),
				"color": pal[0] as Color,
				"age": 0.0,
				"max_age": 0.55,
			})
			for i in 12:
				var ang := _spiral_angle + TAU * float(i) / 12.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 125.0,
					"radius": 8.5,
					"color": pal[i % pal.size()] as Color,
					"kind": "star",
					"age": 0.0,
					"max_age": 1.25,
				})
		"butterfly_dance":
			# Yuyuko / Yukari: twin counter-rotating ghost butterfly rings!
			for i in 10:
				var ang := _spiral_angle + TAU * float(i) / 10.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 105.0,
					"radius": 9.0,
					"color": pal[i % pal.size()] as Color,
					"kind": "butterfly",
					"age": 0.0,
					"max_age": 1.35,
				})
		"phoenix", "crimson_burst":
			for i in 8:
				var ang := _spiral_angle + TAU * float(i) / 8.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 110.0,
					"radius": 10.0,
					"color": pal[i % pal.size()] as Color,
					"kind": "big_orb",
					"age": 0.0,
					"max_age": 1.3,
				})
			for i in 8:
				var ang := _spiral_angle + TAU * (float(i) + 0.5) / 8.0
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 155.0,
					"radius": 7.2,
					"color": pal[(i + 1) % pal.size()] as Color,
					"kind": "rice" if style == "phoenix" else "blade",
					"age": 0.0,
					"max_age": 1.15,
				})
		_:
			var cnt := 10 if _is_hero else 12
			var rad := 9.0 if spell_shape in ["big_orb", "butterfly", "star", "knife"] else 7.2
			for i in cnt:
				var ang := _spiral_angle + TAU * float(i) / float(cnt)
				_projectiles.append({
					"pos": _actor_pos,
					"vel": Vector2.from_angle(ang) * 125.0,
					"radius": rad,
					"color": pal[i % pal.size()] as Color,
					"kind": spell_shape,
					"age": 0.0,
					"max_age": 1.25,
				})
	_spiral_angle += 0.38


func _spawn_hit_sparks() -> void:
	_fx_items.append({
		"kind": "ring",
		"pos": _actor_pos,
		"radius": 28.0,
		"color": Color(0.95, 0.35, 0.28),
		"age": 0.0,
		"max_age": 0.35,
	})


func _spawn_death_burst() -> void:
	_fx_items.append({
		"kind": "ring",
		"pos": _actor_pos,
		"radius": 48.0,
		"color": Color(0.95, 0.82, 0.45) if not _is_hero else _accent,
		"age": 0.0,
		"max_age": 0.7,
	})
	if not _is_hero:
		# Enemy death pops jade XP + gold Qi orbs
		for i in 5:
			var ang := TAU * float(i) / 5.0 + 0.3
			_projectiles.append({
				"pos": _actor_pos,
				"vel": Vector2.from_angle(ang) * 42.0,
				"radius": 5.0,
				"color": Color(0.45, 0.88, 0.72) if i % 2 == 0 else Color(0.95, 0.78, 0.36),
				"kind": "pickup",
				"age": 0.0,
				"max_age": 1.4,
			})


func _resolve_anim_for_state(state_id: String) -> Dictionary:
	var lookup := state_id
	if state_id == "attack":
		lookup = str(_current_variant().get("anim", "attack"))
	if _states_meta.has(lookup):
		return _states_meta[lookup] as Dictionary
	var fallbacks := {
		"shot": ["attack", "idle"],
		"attack": ["shot", "walk", "idle"],
		"spell": ["shot", "attack", "idle"],
		"dash": ["walk", "idle"],
		"hit": ["idle"],
		"death": ["hit", "idle"],
		"walk": ["idle"],
	}
	for fb in fallbacks.get(lookup, ["idle"]):
		if _states_meta.has(fb):
			return _states_meta[fb] as Dictionary
	return {}


func _draw_stage(canvas: Control) -> void:
	var sz := canvas.size
	if sz.x < 4.0 or sz.y < 4.0:
		return

	# Subtle bamboo-night dojo grid
	var grid_col := Color(0.12, 0.17, 0.22, 0.55)
	var step := 28.0
	var gx := fmod(-_sim_time * (36.0 if _active_state == "walk" else 0.0), step)
	while gx < sz.x:
		if gx >= 0.0:
			canvas.draw_line(Vector2(gx, 0.0), Vector2(gx, sz.y), grid_col, 1.0)
		gx += step
	var gy := step
	while gy < sz.y:
		canvas.draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), grid_col, 1.0)
		gy += step

	# Soft floor shadow
	var shadow_alpha := 0.48
	if _active_state == "death":
		shadow_alpha *= clampf(1.0 - fmod(_state_time, 1.9) * 0.55, 0.1, 1.0)
	canvas.draw_circle(_actor_pos + Vector2(0.0, 24.0), 16.0, Color(0.01, 0.02, 0.03, shadow_alpha))

	# Hero Focus graze ring
	if _is_hero and (_focus_mode or _active_state == "idle"):
		var ga := 0.62 if _focus_mode else 0.22
		canvas.draw_arc(_actor_pos, 34.0, 0.0, TAU, 32, Color(_accent.r, _accent.g, _accent.b, ga), 1.6 if _focus_mode else 1.0)

	# Dash afterimages
	for gh in _ghosts:
		var g_alpha := (1.0 - float(gh["age"]) / float(gh["max_age"])) * 0.45
		_draw_actor_sprite(canvas, gh["pos"] as Vector2, float(gh["facing"]), "dash", Color(_accent.r, _accent.g, _accent.b, g_alpha))

	# Mid-layer VFX (slashes, ink lines, barriers, yinyang, expanding rings)
	for fx in _fx_items:
		var ratio := clampf(1.0 - float(fx["age"]) / float(fx["max_age"]), 0.0, 1.0)
		var col: Color = fx["color"] as Color
		var kind := str(fx["kind"])
		var pos: Vector2 = fx["pos"] as Vector2
		if kind == "slash":
			var r := float(fx["radius"])
			canvas.draw_arc(pos, r, -0.95, 0.95, 22, Color(col.r, col.g, col.b, 0.88 * ratio), 4.5 * ratio + 1.0)
			canvas.draw_arc(pos, r * 0.82, -0.78, 0.78, 18, Color(0.96, 0.99, 0.98, 0.75 * ratio), 2.0)
		elif kind == "ink_line":
			var end_p: Vector2 = fx["end"] as Vector2
			canvas.draw_line(pos, end_p, Color(col.r, col.g, col.b, 0.85 * ratio), 10.0 * ratio + 2.0)
			canvas.draw_line(pos, end_p, Color(0.97, 0.99, 0.98, 0.9 * ratio), 2.5)
		elif kind == "barrier":
			var r := float(fx["radius"])
			var btex: Texture2D = _bullet_texs.get("reimu_barrier") as Texture2D
			if btex != null:
				canvas.draw_set_transform(pos, _sim_time * 0.65, Vector2.ONE)
				canvas.draw_texture_rect(btex, Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(1.0, 1.0, 1.0, 0.55 * ratio))
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				canvas.draw_circle(pos, r, Color(col.r, col.g, col.b, 0.14 * ratio))
			canvas.draw_arc(pos, r, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.82 * ratio), 2.0)
		elif kind == "yinyang":
			var orb_r := float(fx["radius"])
			var ytex: Texture2D = _bullet_texs.get("reimu_yinyang") as Texture2D
			for k in 2:
				var ang := _sim_time * 4.5 + float(k) * PI
				var op := pos + Vector2.from_angle(ang) * orb_r
				if ytex != null:
					canvas.draw_set_transform(op, _sim_time * 5.0, Vector2.ONE)
					canvas.draw_texture_rect(ytex, Rect2(-10.0, -10.0, 20.0, 20.0), false, Color.WHITE)
					canvas.draw_set_transform(Vector2.ZERO)
				else:
					canvas.draw_circle(op, 8.5, Color(0.96, 0.94, 0.90, 0.95))
					canvas.draw_arc(op, 8.5, 0.0, PI, 12, col, 3.6)
					canvas.draw_arc(op, 8.5, 0.0, TAU, 16, Color(0.22, 0.08, 0.08, 0.95), 1.6)
		elif kind == "myon":
			var r := float(fx["radius"])
			var mtex: Texture2D = _bullet_texs.get("youmu_myon") as Texture2D
			if mtex != null:
				canvas.draw_texture_rect(mtex, Rect2(pos - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), false, Color(0.85, 1.0, 0.96, 0.95))
			canvas.draw_arc(pos, r * (1.3 - ratio * 0.5), 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.72 * ratio), 1.8)
		elif kind == "ring":
			var r := float(fx["radius"]) * (1.25 - ratio * 0.85)
			canvas.draw_arc(pos, r, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.85 * ratio), 2.4 * ratio + 0.6)

	# Actor sprite (with hit-flash / invuln blink / death fade)
	var mod := Color.WHITE
	if _active_state == "hit":
		var cycle := fmod(_state_time, 1.15)
		if cycle < 0.18:
			mod = Color(1.8, 1.75, 1.7, 1.0)
		elif int(floorf(_state_time * 22.0)) % 2 == 0:
			mod = Color(1.0, 1.0, 1.0, 0.45)
	elif _active_state == "death":
		var cycle := fmod(_state_time, 1.9)
		var fade := clampf(1.0 - maxf(0.0, cycle - 0.65) / 0.85, 0.0, 1.0)
		mod = Color(0.85, 0.82, 0.80, fade)

	_draw_actor_sprite(canvas, _actor_pos, _actor_facing, _active_state, mod)

	# Enemy mini HP bar during Hit state
	if not _is_hero and _active_state == "hit":
		var cycle := fmod(_state_time, 1.15)
		var hp_pct := clampf(0.85 - minf(0.55, cycle * 0.55), 0.2, 0.85)
		var bp := _actor_pos + Vector2(-18.0, -34.0)
		canvas.draw_rect(Rect2(bp, Vector2(36.0, 4.0)), Color(0.05, 0.06, 0.08, 0.9), true)
		canvas.draw_rect(Rect2(bp, Vector2(36.0 * hp_pct, 4.0)), Color(0.88, 0.30, 0.26, 0.96), true)

	# Hero Touhou Focus hitbox core
	if _is_hero and _focus_mode:
		canvas.draw_circle(_actor_pos, 5.5, Color(0.92, 0.22, 0.22, 0.96))
		canvas.draw_circle(_actor_pos, 3.2, Color(1.0, 0.98, 0.95, 1.0))

	# Top-most projectiles (real per-character Touhou etama shapes / pickup orbs)
	for pr in _projectiles:
		var pos: Vector2 = pr["pos"] as Vector2
		var r := float(pr["radius"])
		var col: Color = pr["color"] as Color
		var kind := str(pr["kind"])
		if kind == "pickup":
			var pa := clampf(1.0 - float(pr["age"]) / float(pr["max_age"]), 0.0, 1.0)
			canvas.draw_circle(pos, r + 1.5, Color(col.r, col.g, col.b, 0.32 * pa))
			canvas.draw_circle(pos, r, Color(col.r, col.g, col.b, 0.95 * pa))
			canvas.draw_circle(pos, r * 0.45, Color(1.0, 0.99, 0.96, 0.95 * pa))
			continue

		var tex: Texture2D = _bullet_texs.get(kind, _bullet_texs.get("orb")) as Texture2D
		if tex != null:
			var vel: Vector2 = pr["vel"] as Vector2
			if kind in ["orb", "big_orb"]:
				canvas.draw_circle(pos, r * 1.22, Color(col.r, col.g, col.b, 0.40))
				canvas.draw_texture_rect(tex, Rect2(pos - Vector2(r * 1.45, r * 1.45), Vector2(r * 2.9, r * 2.9)), false, col.lightened(0.18))
				canvas.draw_circle(pos, r * 0.45, Color(1.0, 0.99, 0.97, 0.92))
			elif kind == "star":
				canvas.draw_set_transform(pos, _sim_time * 4.5, Vector2.ONE)
				canvas.draw_texture_rect(tex, Rect2(-r * 1.5, -r * 1.5, r * 3.0, r * 3.0), false, col.lightened(0.22))
				canvas.draw_set_transform(Vector2.ZERO)
			elif kind in ["reimu_ofuda", "youmu_wave"]:
				# Authentic full-color TH10.5 Reimu Ofuda / TH08 Youmu crescent sword-wave (no color washout!)
				var ang := vel.angle() + PI * 0.5
				var mult := 2.1
				canvas.draw_set_transform(pos, ang, Vector2.ONE)
				canvas.draw_texture_rect(tex, Rect2(-r * mult, -r * mult, r * mult * 2.0, r * mult * 2.0), false, Color.WHITE)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				# Oriented projectiles: blade, kunai, knife, scale, rice, butterfly
				var ang := vel.angle() + PI * 0.5
				var mult := 1.55 if kind in ["knife", "butterfly"] else 1.45
				canvas.draw_set_transform(pos, ang, Vector2.ONE)
				canvas.draw_texture_rect(tex, Rect2(-r * mult, -r * mult, r * mult * 2.0, r * mult * 2.0), false, col.lightened(0.22))
				canvas.draw_set_transform(Vector2.ZERO)
		else:
			canvas.draw_circle(pos, r, col)
			canvas.draw_circle(pos, r * 0.5, Color(1.0, 0.99, 0.96, 0.96))


func _draw_actor_sprite(canvas: Control, pos: Vector2, facing: float, state_id: String, modulate_col: Color) -> void:
	if modulate_col.a <= 0.01:
		return
	var anim := _resolve_anim_for_state(state_id)
	if not anim.is_empty():
		var tex: Texture2D = anim["tex"] as Texture2D
		var frames: int = int(anim["frames"])
		var fw: int = int(anim["fw"])
		var fh: int = int(anim["fh"])
		var piv_x: float = float(anim["pivot_x"])
		var piv_y: float = float(anim["pivot_y"])
		var fps := 12.0 if state_id in ["dash", "attack", "spell"] else (9.0 if state_id == "walk" else 7.5)
		var fidx := 0
		if state_id == "death":
			var cycle := fmod(_state_time, 1.9)
			fidx = mini(frames - 1, int(floorf(cycle * 9.0)))
		else:
			fidx = int(floorf(_sim_time * fps)) % frames
		var src := Rect2(float(fidx * fw), 0.0, float(fw), float(fh))
		var target_h := 66.0 if fh >= 56 else 44.0
		var sc := target_h / float(maxi(1, fh))
		canvas.draw_set_transform(pos, 0.0, Vector2(facing, 1.0))
		var dst := Rect2(-piv_x * sc, -piv_y * sc, float(fw) * sc, float(fh) * sc)
		canvas.draw_texture_rect_region(tex, dst, src, modulate_col)
		canvas.draw_set_transform(Vector2.ZERO)
		return

	# Clean floating portrait fallback for STG-only bosses without fighting-game strips yet
	if _fallback_tex != null:
		var tw := float(maxi(1, _fallback_tex.get_width()))
		var th := float(maxi(1, _fallback_tex.get_height()))
		var sc := 72.0 / maxf(tw, th)
		var dw := tw * sc
		var dh := th * sc
		canvas.draw_set_transform(pos, 0.0, Vector2(facing, 1.0))
		canvas.draw_texture_rect(_fallback_tex, Rect2(-dw * 0.5, -dh * 0.55, dw, dh), false, modulate_col)
		canvas.draw_set_transform(Vector2.ZERO)


class _StageCanvas extends Control:
	var owner_stage: CodexAnimStage = null

	func _draw() -> void:
		if owner_stage != null:
			owner_stage._draw_stage(self)

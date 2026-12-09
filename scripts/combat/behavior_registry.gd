class_name BehaviorRegistry
extends RefCounted

## Central pluggable factory mapping JSON IDs -> small behavior scripts.
## Adding new heroes, techniques, inner arts, or custom ultimate effects only registers
## an entry here without modifying BattleWorld's simulation loop.

static var _custom_techniques: Dictionary = {}
static var _custom_inner_arts: Dictionary = {}
static var _custom_ultimates: Dictionary = {}


static func register_technique(tech_id: String, factory: Callable) -> void:
	_custom_techniques[tech_id] = factory


static func register_inner_art(art_id: String, factory: Callable) -> void:
	_custom_inner_arts[art_id] = factory


static func register_ultimate_effect(ult_id: String, fn: Callable) -> void:
	_custom_ultimates[ult_id] = fn


static func create_technique(tech_id: String) -> TechniqueBase:
	var def := GameData.get_technique(tech_id)
	if def.is_empty():
		return null
	var inst: TechniqueBase = null
	if _custom_techniques.has(tech_id):
		inst = (_custom_techniques[tech_id] as Callable).call() as TechniqueBase
	else:
		match tech_id:
			"tech_youmu_louguan": inst = TechYoumuLouguan.new()
			"tech_youmu_hakurou": inst = TechYoumuHakurou.new()
			"tech_youmu_myon": inst = TechYoumuMyon.new()
			"tech_reimu_ofuda": inst = TechReimuOfuda.new()
			"tech_reimu_yinyang": inst = TechReimuYinyang.new()
			"tech_reimu_barrier": inst = TechReimuBarrier.new()
			"tech_common_flying_dagger": inst = TechCommonFlyingDagger.new()
			"tech_common_taiji_wave": inst = TechCommonTaijiWave.new()
			_: inst = TechniqueBase.new()
	inst.setup(def)
	return inst


static func create_inner_art(art_id: String) -> InnerArtBase:
	var def := GameData.get_inner_art(art_id)
	if def.is_empty():
		return null
	var inst: InnerArtBase = null
	if _custom_inner_arts.has(art_id):
		inst = (_custom_inner_arts[art_id] as Callable).call() as InnerArtBase
	else:
		match art_id:
			"art_counter_breath": inst = ArtCounterBreath.new()
			"art_afterimage": inst = ArtAfterimage.new()
			"art_parry_stance": inst = ArtParryStance.new()
			"art_focus_sutra": inst = ArtFocusSutra.new()
			_: inst = InnerArtBase.new()
	inst.setup(def)
	return inst


static func execute_ultimate_effect(ult_id: String, world: Object, slot: UltimateSlot, radius: float, dmg: float, accent: Color) -> bool:
	if _custom_ultimates.has(ult_id):
		(_custom_ultimates[ult_id] as Callable).call(world, slot, radius, dmg, accent)
		return true

	match ult_id:
		"ult_youmu_eternal":
			# Crisscrossing full-screen ink sword web + full clear
			world.enemies.damage_enemies_in_circle(world.player_pos, radius, dmg, ult_id, world.bus, 60.0)
			world.bullets.clear_bullets_in_circle(world.player_pos, radius, ult_id, "ultimate", world.bus)
			for i in 5:
				var ang := float(i) * (PI / 5.0)
				var d := Vector2.from_angle(ang) * radius * 0.85
				world.bus.line_slash_vfx.emit(world.player_pos - d, world.player_pos + d, 26.0, accent)
			world.bus.shockwave_vfx.emit(world.player_pos, radius, accent)
			return true
		"ult_youmu_sakura":
			# Three sakura crescent arcs
			var aim: Vector2 = world.get_aim_direction(320.0)
			for offset in [-0.7, 0.0, 0.7]:
				var d := aim.rotated(offset)
				world.enemies.damage_enemies_in_arc(world.player_pos, d, radius, 0.62, dmg, ult_id, world.bus)
				world.bullets.clear_bullets_in_arc(world.player_pos, d, radius, 0.62, ult_id, "ultimate", world.bus)
				world.bus.slash_vfx.emit(world.player_pos, d, radius, 0.62, accent)
			return true
		"ult_youmu_twin":
			var aim: Vector2 = world.get_aim_direction(320.0)
			world.enemies.damage_enemies_in_arc(world.player_pos, aim, radius, 0.85, dmg, ult_id, world.bus)
			world.bullets.clear_bullets_in_arc(world.player_pos, aim, radius, 0.85, ult_id, "ultimate", world.bus)
			world.bus.slash_vfx.emit(world.player_pos, aim, radius, 0.85, accent)
			world.bus.slash_vfx.emit(world.player_pos, aim.rotated(0.35), radius * 0.9, 0.55, Color(0.92, 0.98, 0.96))
			return true
		"ult_reimu_fantasy":
			# Seven homing rainbow spirit bursts + wide clear
			world.bullets.clear_bullets_in_circle(world.player_pos, radius, ult_id, "ultimate", world.bus)
			var bursts := maxi(3, int(slot.params.get("orb_bursts", 7)))
			for i in bursts:
				var ang := TAU * float(i) / float(bursts)
				var v := Vector2.from_angle(ang) * 460.0
				world.bullets.spawn_player_bullet(world.player_pos, v, 18.0, dmg * 0.45, accent, 3, 7.5, 2.2, ult_id, true)
			world.enemies.damage_enemies_in_circle(world.player_pos, radius * 0.55, dmg * 0.6, ult_id, world.bus, 100.0)
			world.bus.shockwave_vfx.emit(world.player_pos, radius, accent)
			return true
		"ult_reimu_duplex":
			var cleared: int = world.bullets.clear_bullets_in_circle(world.player_pos, radius, ult_id, "ultimate", world.bus)
			if cleared > 0:
				world.orbs.spawn_orb(world.player_pos + Vector2(24.0, 0.0), "qi", float(cleared) * 2.0)
			world.enemies.damage_enemies_in_circle(world.player_pos, radius, dmg, ult_id, world.bus, 95.0)
			world.bus.shockwave_vfx.emit(world.player_pos, radius * 0.6, Color(0.98, 0.88, 0.62))
			world.bus.shockwave_vfx.emit(world.player_pos, radius, accent)
			return true
		"ult_reimu_dragon":
			world.bullets.clear_bullets_in_circle(world.player_pos, radius, ult_id, "ultimate", world.bus)
			world.enemies.damage_enemies_in_circle(world.player_pos, radius, dmg, ult_id, world.bus, 160.0)
			world.bus.shockwave_vfx.emit(world.player_pos, radius, accent)
			return true
	return false

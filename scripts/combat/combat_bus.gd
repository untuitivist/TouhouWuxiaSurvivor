class_name CombatBus
extends RefCounted

## Per-run decoupled domain event bus owned by BattleWorld.
## Inner arts, decoupled ultimate triggers, VFX/Hitstop, Audio, HUD callouts,
## and CodexBridge subscribe here without mutating or coupling core simulation.

signal dash_started(origin: Vector2, dir: Vector2)
signal dash_finished(pos: Vector2)
signal focus_tick(dt: float, held_sec: float)
signal focus_released(held_sec: float, pos: Vector2)

signal bullet_grazed(pos: Vector2, is_perfect_dash: bool)
signal bullet_cleared(pos: Vector2, source_tag: String, clear_type: String)

signal enemy_encountered(enemy_def_id: String)
signal enemy_damaged(enemy_idx: int, damage: float, pos: Vector2, source_tag: String)
signal enemy_killed(enemy_def_id: String, pos: Vector2, is_boss: bool)
signal player_damaged(damage: float, hp_after: float, max_hp: float, pos: Vector2)
signal orb_collected(kind: String, amount: float, pos: Vector2)

signal slash_vfx(origin: Vector2, dir: Vector2, radius: float, half_angle: float, color: Color)
signal shockwave_vfx(center: Vector2, radius: float, color: Color)
signal line_slash_vfx(start_pos: Vector2, end_pos: Vector2, width: float, color: Color)
signal ultimate_triggered(ult_id: String, surface_name: String, crack_name: String, accent: Color)

signal boss_spawned(boss_id: String, name: String)
signal boss_phase_broken(boss_id: String, phase: int, crack_lore_id: String)
signal stele_cleared(stele_id: String)
signal level_up_ready(new_level: int, choices: Array[Dictionary])
signal run_ended(victory: bool, summary: Dictionary)

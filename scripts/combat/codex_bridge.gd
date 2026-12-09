class_name CodexBridge
extends RefCounted

## Decoupled bridge connecting CombatBus events to CodexProgress persistence.
## BattleWorld never imports or manipulates Codex UI/save files directly.

var progress: CodexProgress


func _init(p_progress: CodexProgress = null) -> void:
	if p_progress != null:
		progress = p_progress
	else:
		progress = CodexProgress.new()
		progress.load_progress()


func bind_to_bus(bus: CombatBus) -> void:
	if bus == null:
		return
	bus.enemy_encountered.connect(_on_enemy_encountered)
	bus.boss_phase_broken.connect(_on_boss_phase_broken)
	bus.stele_cleared.connect(_on_stele_cleared)


func _on_enemy_encountered(enemy_def_id: String) -> void:
	progress.mark_discovered(enemy_def_id, true)


func _on_boss_phase_broken(boss_id: String, _phase: int, _crack_lore_id: String) -> void:
	progress.mark_cracked(boss_id, true)


func _on_stele_cleared(stele_id: String) -> void:
	progress.mark_discovered(stele_id, true)
	progress.mark_cracked(stele_id, true)

extends Node

## Lightweight cross-scene run session state (Autoload: RunSession).
## Carries selected hero, stage, difficulty preset, optional dev curve override,
## and RNG seed between Title/Difficulty Select and Battle.

var hero_id: String = "hero_youmu"
var stage_id: String = "stage_01_bamboo"
var difficulty_id: String = "normal"
var stage_override: Dictionary = {}
var run_seed: int = 0
var last_run_summary: Dictionary = {}


func configure_run(
	raw_hero_id: String,
	p_difficulty_id: String = "normal",
	target_stage: String = "stage_01_bamboo",
	p_stage_override: Dictionary = {},
	custom_seed: int = 0
) -> void:
	hero_id = normalize_hero_id(raw_hero_id)
	difficulty_id = p_difficulty_id if p_difficulty_id != "" else "normal"
	stage_id = target_stage if target_stage != "" else "stage_01_bamboo"
	stage_override = p_stage_override.duplicate(true) if OS.is_debug_build() else {}
	run_seed = custom_seed


func normalize_hero_id(raw_id: String) -> String:
	var cleaned := raw_id.strip_edges()
	if cleaned == "":
		return "hero_youmu"
	if cleaned.begins_with("hero_"):
		return cleaned
	return "hero_" + cleaned

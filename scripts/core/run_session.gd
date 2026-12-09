extends Node

## Lightweight cross-scene run session state (Autoload: RunSession).
## Carries selected hero, stage, and RNG seed between Title/Select and Battle
## without coupling UI overlays directly to combat scenes.

var hero_id: String = "hero_youmu"
var stage_id: String = "stage_01_bamboo"
var run_seed: int = 0
var last_run_summary: Dictionary = {}


func configure_run(raw_hero_id: String, target_stage: String = "stage_01_bamboo", custom_seed: int = 0) -> void:
	hero_id = normalize_hero_id(raw_hero_id)
	stage_id = target_stage if target_stage != "" else "stage_01_bamboo"
	run_seed = custom_seed


func normalize_hero_id(raw_id: String) -> String:
	var cleaned := raw_id.strip_edges()
	if cleaned == "":
		return "hero_youmu"
	if cleaned.begins_with("hero_"):
		return cleaned
	return "hero_" + cleaned

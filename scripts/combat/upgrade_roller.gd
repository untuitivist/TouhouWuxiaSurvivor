class_name UpgradeRoller
extends RefCounted

## Pool-A Upgrade Choice Generator (Self-identity + Free-form Build Craft):
## Offers 3 choices from:
##   - Owned technique upgrades & breakthroughs (Lv3/Lv5)
##   - Current hero's remaining exclusive techniques (up to MAX_TECHNIQUES)
##   - Universal wuxia common techniques (pool == "common")
##   - Universal inner arts (up to MAX_INNER_ARTS)
##   - Current hero's remaining decoupled ultimates (up to MAX_ULTIMATES)
##   - Fallback vital recovery / stat boost when all equipped slots are maxed.

const MAX_TECHNIQUES := 5
const MAX_INNER_ARTS := 4
const MAX_ULTIMATES := 3


static func roll_choices(world: Object, count: int = 3) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []

	# Hidden-state Skill Tree mode: when BattleWorld has a SkillTreeState, 3-pick-1 samples
	# STRICTLY from legal frontier nodes of the skill tree DAG (zero duplicated upgrade rules!).
	if world.get("skill_tree") != null and world.skill_tree.has_tree():
		pool = world.skill_tree.get_frontier_choices()
		return _sample_weighted_or_fallback(world, pool, count)

	var hero_def: Dictionary = world.hero_def
	var hero_id := str(hero_def.get("id", ""))
	var exclusive_techs: Array = hero_def.get("exclusive_techniques", [])
	var exclusive_ults: Array = hero_def.get("exclusive_ultimates", [])

	# 1. Techniques (owned upgrades + Pool-A eligible new unlocks)
	var owned_tech_map: Dictionary = {}
	for t in world.techniques:
		owned_tech_map[t.id] = t
		if t.level < t.max_level:
			var next_lvl: int = t.level + 1
			var bt_map: Dictionary = t.def.get("breakthroughs", {})
			var bt: Variant = bt_map.get(str(next_lvl), null)
			var title := "%s Lv.%d" % [str(t.def.get("name", t.id)), next_lvl]
			var desc := str(t.def.get("summary", ""))
			var tag := "招式进阶"
			if bt is Dictionary:
				title = "%s · %s" % [str(t.def.get("name", t.id)), str((bt as Dictionary).get("name", "破境"))]
				desc = str((bt as Dictionary).get("desc", desc))
				tag = "招式破境"
			pool.append({
				"kind": "technique",
				"id": t.id,
				"title": title,
				"tag": tag,
				"desc": desc,
				"accent": str(t.def.get("accent", "#73C2AB")),
				"weight": 14 if bt is Dictionary else 10,
			})

	if world.techniques.size() < MAX_TECHNIQUES:
		for td in GameData.get_all_techniques():
			var tid := str(td.get("id", ""))
			if owned_tech_map.has(tid):
				continue
			var is_common := str(td.get("pool", "")) == "common"
			var is_hero_excl := exclusive_techs.has(tid) or str(td.get("owner", "")) == hero_id
			if not is_common and not is_hero_excl:
				continue
			pool.append({
				"kind": "technique",
				"id": tid,
				"title": "新招式 · %s" % str(td.get("name", tid)),
				"tag": "本门绝艺" if is_hero_excl else "江湖散招",
				"desc": str(td.get("summary", "")),
				"accent": str(td.get("accent", "#A6BDD9")),
				"weight": 11 if is_hero_excl else 8,
			})

	# 2. Universal Inner Arts
	var owned_art_map: Dictionary = {}
	for a in world.inner_arts:
		owned_art_map[a.id] = a
		if a.level < a.max_level:
			pool.append({
				"kind": "inner_art",
				"id": a.id,
				"title": "%s Lv.%d" % [str(a.def.get("name", a.id)), a.level + 1],
				"tag": "心法精进",
				"desc": str(a.def.get("summary", "")),
				"accent": str(a.def.get("accent", "#E5B567")),
				"weight": 9,
			})

	if world.inner_arts.size() < MAX_INNER_ARTS:
		for ad in GameData.get_all_inner_arts():
			var aid := str(ad.get("id", ""))
			if owned_art_map.has(aid):
				continue
			pool.append({
				"kind": "inner_art",
				"id": aid,
				"title": "心法 · %s" % str(ad.get("name", aid)),
				"tag": str(ad.get("tag", "江湖心法")),
				"desc": str(ad.get("summary", "")),
				"accent": str(ad.get("accent", "#E5B567")),
				"weight": 10,
			})

	# 3. Decoupled Ultimates (character exclusive)
	var owned_ult_map: Dictionary = {}
	for u in world.ultimates:
		owned_ult_map[u.id] = u
	if world.ultimates.size() < MAX_ULTIMATES:
		for uid in exclusive_ults:
			var sid := str(uid)
			if owned_ult_map.has(sid):
				continue
			var ud := GameData.get_ultimate(sid)
			if ud.is_empty():
				continue
			pool.append({
				"kind": "ultimate",
				"id": sid,
				"title": "绝学 · %s" % str(ud.get("name", sid)),
				"tag": "秘传绝学",
				"desc": str(ud.get("summary", "")),
				"accent": str(ud.get("accent", "#E8A2B0")),
				"weight": 9,
			})

	return _sample_weighted_or_fallback(world, pool, count)


static func _sample_weighted_or_fallback(world: Object, pool: Array[Dictionary], count: int) -> Array[Dictionary]:
	# Weighted sampling without replacement using BattleWorld's deterministic RNG
	var chosen: Array[Dictionary] = []
	var available := pool.duplicate()
	while chosen.size() < count and not available.is_empty():
		var total_w := 0
		for c in available:
			total_w += maxi(1, int(c.get("weight", 1)))
		var roll: int = world.rng.randi_range(1, maxi(1, total_w))
		var acc := 0
		var pick_idx := 0
		for i in available.size():
			acc += maxi(1, int(available[i].get("weight", 1)))
			if roll <= acc:
				pick_idx = i
				break
		chosen.append(available[pick_idx])
		available.remove_at(pick_idx)

	# Safe fallback if every slot is maxed out
	while chosen.size() < count:
		chosen.append({
			"kind": "vitality",
			"id": "vital_elixir",
			"title": "调息固本",
			"tag": "内息回复",
			"desc": "回复 30 点气血并永久提升 6% 全招式伤害。",
			"accent": "#E6B85C",
			"weight": 1,
		})
	return chosen

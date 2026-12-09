class_name SkillTreeState
extends RefCounted

## Pure-simulation DAG Skill Tree engine (Zero UI, 100% deterministic).
## Serves as the SINGLE source of truth for BOTH:
##   - Visible interactive Skill Tree mode ("tree")
##   - Classic 3-pick-1 draft mode ("draft3") where the tree acts as the hidden prerequisite graph!

var hero_id: String = ""
var tree_title: String = "悟道脉络"
var tree_subtitle: String = ""
var branches: Array[Dictionary] = []
var node_order: Array[String] = []
var nodes: Dictionary = {}        # node_id -> node def Dictionary
var ranks: Dictionary = {}        # node_id -> current int rank
var skill_points: int = 0
var total_invested: int = 0


func initialize(p_hero_id: String) -> void:
	hero_id = p_hero_id
	branches.clear()
	node_order.clear()
	nodes.clear()
	ranks.clear()
	skill_points = 0
	total_invested = 0

	var tree_def := GameData.get_skill_tree(hero_id)
	if tree_def.is_empty():
		return
	tree_title = str(tree_def.get("title", "悟道脉络"))
	tree_subtitle = str(tree_def.get("subtitle", ""))
	var raw_branches: Variant = tree_def.get("branches", [])
	if raw_branches is Array:
		for b in raw_branches:
			if b is Dictionary:
				branches.append((b as Dictionary).duplicate(true))
	var raw_nodes: Variant = tree_def.get("nodes", [])
	if raw_nodes is Array:
		for n in raw_nodes:
			if not (n is Dictionary):
				continue
			var nd := (n as Dictionary).duplicate(true)
			var nid := str(nd.get("id", ""))
			if nid == "":
				continue
			nodes[nid] = nd
			node_order.append(nid)
			ranks[nid] = maxi(0, int(nd.get("start_rank", 0)))


func has_tree() -> bool:
	return not node_order.is_empty()


func get_rank(node_id: String) -> int:
	return int(ranks.get(node_id, 0))


func get_max_rank(node_id: String) -> int:
	var nd: Dictionary = nodes.get(node_id, {}) as Dictionary
	return maxi(1, int(nd.get("max_rank", 1)))


func is_maxed(node_id: String) -> bool:
	return get_rank(node_id) >= get_max_rank(node_id)


func are_prereqs_met(node_id: String) -> bool:
	var nd: Dictionary = nodes.get(node_id, {}) as Dictionary
	if nd.is_empty():
		return false
	var reqs: Variant = nd.get("requires", [])
	if reqs is Array:
		for r in reqs:
			if not (r is Dictionary):
				continue
			var r_id := str((r as Dictionary).get("node", ""))
			var min_r := int((r as Dictionary).get("min_rank", 1))
			if get_rank(r_id) < min_r:
				return false
	var excls: Variant = nd.get("excludes", [])
	if excls is Array:
		for ex_id in excls:
			if get_rank(str(ex_id)) > 0:
				return false
	return true


func is_node_investable(node_id: String) -> bool:
	if not nodes.has(node_id):
		return false
	if is_maxed(node_id):
		return false
	return are_prereqs_met(node_id)


func can_spend_on(node_id: String) -> bool:
	return skill_points > 0 and is_node_investable(node_id)


func has_any_investable() -> bool:
	for nid in node_order:
		if is_node_investable(nid):
			return true
	return false


func find_node_by_target(kind: String, target_id: String) -> String:
	for nid in node_order:
		var nd: Dictionary = nodes[nid] as Dictionary
		if str(nd.get("kind", "")) == kind and str(nd.get("target_id", "")) == target_id:
			return nid
	return ""


func get_node_display(node_id: String) -> Dictionary:
	var nd: Dictionary = nodes.get(node_id, {}) as Dictionary
	if nd.is_empty():
		return {}
	var cur := get_rank(node_id)
	var mx := get_max_rank(node_id)
	var next_rank := mini(mx, cur + 1)
	var kind := str(nd.get("kind", "stat"))
	var target_id := str(nd.get("target_id", ""))
	var base_name := str(nd.get("name", node_id))
	var tag := str(nd.get("tag", ""))
	var desc := str(nd.get("summary", ""))
	var accent := str(nd.get("accent", "#73C2AB"))
	var next_is_breakthrough := false
	var breakthrough_note := ""

	if kind == "technique" and target_id != "":
		var td := GameData.get_technique(target_id)
		if desc == "":
			desc = str(td.get("summary", ""))
		if accent == "":
			accent = str(td.get("accent", "#73C2AB"))
		var bt_map: Dictionary = td.get("breakthroughs", {}) as Dictionary
		if cur < mx and bt_map.has(str(next_rank)):
			var bt := bt_map[str(next_rank)] as Dictionary
			next_is_breakthrough = true
			breakthrough_note = "%s：%s" % [str(bt.get("name", "破境")), str(bt.get("desc", ""))]
	elif kind == "inner_art" and target_id != "":
		var ad := GameData.get_inner_art(target_id)
		if desc == "":
			desc = str(ad.get("summary", ""))
	elif kind == "ultimate" and target_id != "":
		var ud := GameData.get_ultimate(target_id)
		if desc == "":
			desc = str(ud.get("summary", ""))
		if cur >= 1 and nd.has("stat_mods"):
			desc += "\n后续进阶：每阶额外增强绝学与全招式威能。"

	var prereq_list: Array[Dictionary] = []
	var reqs: Variant = nd.get("requires", [])
	if reqs is Array:
		for r in reqs:
			if not (r is Dictionary):
				continue
			var rid := str((r as Dictionary).get("node", ""))
			var min_r := int((r as Dictionary).get("min_rank", 1))
			var r_def: Dictionary = nodes.get(rid, {}) as Dictionary
			var r_name := str(r_def.get("name", rid))
			prereq_list.append({
				"node": rid,
				"label": "%s Lv.%d" % [r_name, min_r],
				"met": get_rank(rid) >= min_r,
			})

	var title := base_name
	if cur == 0:
		title = "%s（未习得）" % base_name
	elif cur >= mx:
		title = "%s · 圆满" % base_name
	elif next_is_breakthrough:
		title = "%s Lv.%d → 破境" % [base_name, cur]
	else:
		title = "%s Lv.%d → Lv.%d" % [base_name, cur, next_rank]

	return {
		"node_id": node_id,
		"branch": str(nd.get("branch", "")),
		"tier": str(nd.get("tier", "branch")),
		"glyph": str(nd.get("glyph", base_name.substr(0, 1))),
		"kind": kind,
		"target_id": target_id,
		"name": base_name,
		"title": title,
		"tag": "招式破境" if next_is_breakthrough else tag,
		"desc": breakthrough_note if next_is_breakthrough else desc,
		"base_desc": desc,
		"breakthrough_note": breakthrough_note,
		"next_is_breakthrough": next_is_breakthrough,
		"accent": accent,
		"rank": cur,
		"max_rank": mx,
		"prereqs": prereq_list,
		"prereqs_met": are_prereqs_met(node_id),
		"investable": is_node_investable(node_id),
		"can_spend": can_spend_on(node_id),
		"maxed": cur >= mx,
		"pos": nd.get("pos", [0, 0]),
		"weight": int(nd.get("weight", 10)) + (4 if next_is_breakthrough else 0),
	}


func get_frontier_choices() -> Array[Dictionary]:
	# Hidden-state bridge for 3-pick-1 draft mode ("draft3"):
	# Only nodes whose prerequisites are satisfied and not yet maxed can enter the draft pool!
	var out: Array[Dictionary] = []
	for nid in node_order:
		if not is_node_investable(nid):
			continue
		var info := get_node_display(nid)
		out.append({
			"node_id": nid,
			"kind": info["kind"],
			"id": info["target_id"] if str(info["target_id"]) != "" else nid,
			"title": str(info["name"]) if int(info["rank"]) == 0 else str(info["title"]),
			"tag": str(info["tag"]),
			"desc": str(info["desc"]),
			"accent": str(info["accent"]),
			"weight": int(info["weight"]),
		})
	return out


func invest_node(node_id: String, world: Object, spend_point: bool = true) -> bool:
	if spend_point and skill_points <= 0:
		return false
	if not is_node_investable(node_id):
		return false

	var nd: Dictionary = nodes[node_id] as Dictionary
	var prev_rank := get_rank(node_id)
	var new_rank := prev_rank + 1
	ranks[node_id] = new_rank
	if spend_point:
		skill_points = maxi(0, skill_points - 1)
	total_invested += 1

	var kind := str(nd.get("kind", "stat"))
	var target_id := str(nd.get("target_id", ""))
	if kind == "technique" and target_id != "":
		world.equip_technique(target_id)
	elif kind == "inner_art" and target_id != "":
		world.equip_inner_art(target_id)
	elif kind == "ultimate" and target_id != "":
		if prev_rank == 0:
			world.equip_ultimate(target_id)
	# Apply any stat modifiers attached to stat nodes or post-unlock ultimate upgrades
	var mods: Variant = nd.get("stat_mods", [])
	var mod_stacks := new_rank if kind != "ultimate" else maxi(0, new_rank - int(nd.get("start_rank", 0)))
	if mods is Array and mod_stacks > 0:
		for m in mods:
			if not (m is Dictionary):
				continue
			var md := m as Dictionary
			var stat_name := str(md.get("stat", ""))
			var op := str(md.get("op", "pct"))
			var per_rank := float(md.get("per_rank", 0.0))
			if stat_name != "":
				world.stats.set_mod(stat_name, "tree_" + node_id, op, per_rank * float(mod_stacks), -1.0)
	var heal_amt := float(nd.get("heal_on_rank", 0.0))
	if heal_amt > 0.0:
		world.hp = minf(world.stats.get_value("max_hp", 100.0), world.hp + heal_amt)
	return true

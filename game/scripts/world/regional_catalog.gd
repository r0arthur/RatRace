extends RefCounted

# Read-only presentation records. Authoritative conversations and operations
# continue through WorldService; a scenery inspection cannot create an action.
static func lookup(tree: SceneTree, entity_id: String) -> Dictionary:
	for group: String in ["regional_sites", "regional_personnel", "surveillance_cameras", "robots", "ai_equipment", "construction_machines", "walkable_interiors", "company_terminals"]:
		for view: Node in tree.get_nodes_in_group(group):
			if view.get("entity_id") == entity_id:
				return view.call("information")
	return {}

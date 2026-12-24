extends RefCounted
# Round props stay light: none uses Godot's 64-segment defaults, and the whole scene keeps to a triangle budget.
const BUDGET := 600000 # About 0.5 million when written; it was 1.39 million with the defaults.
const MOST_SEGMENTS := 32

static func triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(surface)
		var points: int = arrays[Mesh.ARRAY_VERTEX].size() if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX].size()
		count += points / 3
	return count

static func verify(suite: SceneTree, game: Node) -> void:
	var total := 0
	var round_props := 0
	var heavy: Array[String] = []
	var known: Dictionary = {}
	var waiting: Array[Node] = [game]
	while not waiting.is_empty():
		var node: Node = waiting.pop_back()
		waiting.append_array(node.get_children())
		var mesh: Mesh = null
		var copies := 1
		if node is MeshInstance3D: mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
			copies = node.multimesh.instance_count
		if mesh == null: continue
		if mesh is CylinderMesh or mesh is SphereMesh or mesh is CapsuleMesh:
			round_props += copies
			if mesh.radial_segments > MOST_SEGMENTS or mesh.rings > 8: heavy.append(String(game.get_path_to(node)))
		if not node.is_visible_in_tree(): continue
		if not known.has(mesh): known[mesh] = triangles(mesh)
		total += int(known[mesh]) * copies
	suite.require(round_props > 500, "the street's round props are there to measure")
	suite.require(heavy.is_empty(), "round props are made by round_mesh.gd, not with 64-segment defaults: %s" % str(heavy.slice(0, 5)))
	suite.require(total > 100000 and total < BUDGET, "the scene keeps to %d triangles: %d" % [BUDGET, total])
	print("ROUND_MESH_PASS:props=%d triangles=%d" % [round_props, total])

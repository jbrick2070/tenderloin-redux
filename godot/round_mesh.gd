extends RefCounted
## Round props with only the detail they show. Godot's own defaults are 64 segments, meant for one large shape seen close up;
## the street has hundreds of small ones, and those defaults were most of the scene's triangles.
const DISC := 32 ## Segments for the wide, flat discs people stand on or look straight at.

static func cylinder(segments := 14) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh

static func sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh

static func capsule() -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 4
	return mesh

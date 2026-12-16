class_name Drive3DSurfaceCatalog
extends RefCounted
## Numeric material snapshots, independent of track geometry and physics owner.
var _entries: Dictionary = {}

func replace(definitions: Array[Drive3DSurfaceDefinition]) -> bool:
	var next: Dictionary = {}
	for material: Drive3DSurfaceDefinition in definitions:
		if material == null or not material.valid() or next.has(material.id):
			return false
		next[material.id] = material.duplicate(true)
	_entries = next
	return true

func contains(id: StringName) -> bool:
	return _entries.has(id)

func resolve(id: StringName) -> Drive3DSurfaceDefinition:
	var material: Drive3DSurfaceDefinition = _entries.get(id)
	return material.duplicate(true) as Drive3DSurfaceDefinition if material != null else null

static func standard() -> Drive3DSurfaceCatalog:
	var catalog := Drive3DSurfaceCatalog.new()
	var entries: Array[Drive3DSurfaceDefinition] = []
	# Candidate tuning, not empirical material measurements.
	var ids: Array[StringName] = [&"asphalt", &"gravel", &"dirt", &"grass", &"sand", &"low_grip"]
	var coefficients: Array[Vector3] = [
		Vector3(1.0, 1.0, 0.015), Vector3(0.65, 0.55, 0.04),
		Vector3(0.75, 0.65, 0.045), Vector3(0.43, 0.35, 0.055),
		Vector3(0.40, 0.30, 0.13), Vector3(0.16, 0.12, 0.01)]
	for i: int in range(ids.size()):
		var material := Drive3DSurfaceDefinition.new()
		material.id = ids[i]
		material.grip_multiplier = coefficients[i].x
		material.lateral_grip_multiplier = coefficients[i].y
		material.rolling_resistance = coefficients[i].z
		material.effects_tags.append(ids[i])
		if i in [1, 2, 4]:
			material.effects_tags.append(&"dust")
		if i == 0:
			material.effects_tags.append(&"tire_marks")
		entries.append(material)
	catalog.replace(entries)
	return catalog

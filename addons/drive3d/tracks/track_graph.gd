class_name Drive3DTrackGraph
extends Resource
## Explicit directed topology. No proximity-based or reverse auto-links.
@export var paths: Array[Drive3DTrackPath] = []
@export var links: Array[Drive3DNavigationLink] = []

func path(id: StringName) -> Drive3DTrackPath:
	for item: Drive3DTrackPath in paths:
		if item != null and item.id == id:
			return item
	return null

func length_m(id: StringName) -> float:
	var item: Drive3DTrackPath = path(id)
	return item.spline.length_m() if item != null and item.valid() else 0.0

func sample(id: StringName, distance_m: float) -> Drive3DTrackFrame:
	var item: Drive3DTrackPath = path(id)
	return item.spline.sample(distance_m) if item != null and item.valid() else null

func successors(id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for link: Drive3DNavigationLink in links:
		if link != null and link.from_id == id:
			result.append(link.to_id)
	# StringName default ordering is not lexicographic; compare strings explicitly.
	result.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return result

func maneuver(from_id: StringName, to_id: StringName) -> StringName:
	for link: Drive3DNavigationLink in links:
		if link != null and link.from_id == from_id and link.to_id == to_id:
			return link.maneuver
	return &""

func route(start: StringName, goal: StringName, allow_airborne: bool = false) -> Array[StringName]:
	if not validate().is_empty() or path(start) == null or path(goal) == null:
		return []
	if not allow_airborne and (path(start).airborne or path(goal).airborne):
		return []
	var queue: Array[StringName] = [start]
	var previous: Dictionary = {start: &""}
	var cursor: int = 0
	while cursor < queue.size():
		var id: StringName = queue[cursor]
		cursor += 1
		if id == goal:
			var result: Array[StringName] = []
			while id != &"":
				result.push_front(id)
				id = previous[id]
			return result
		for next: StringName in successors(id):
			if not previous.has(next) and (allow_airborne or not path(next).airborne):
				previous[next] = id
				queue.append(next)
	return []

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var ids: Dictionary = {}
	for item: Drive3DTrackPath in paths:
		if item == null or not item.valid() or ids.has(item.id):
			errors.append("invalid or duplicate path")
		else:
			ids[item.id] = item
	var seen: Dictionary = {}
	for link: Drive3DNavigationLink in links:
		if link == null:
			errors.append("null navigation link")
			continue
		var a: Drive3DTrackPath = ids.get(link.from_id)
		var b: Drive3DTrackPath = ids.get(link.to_id)
		var pair: Array = [link.from_id, link.to_id]
		if a == null or b == null or not Drive3DContract.valid_id(link.maneuver) or not Drive3DContract.valid_id(link.from_id) or not Drive3DContract.valid_id(link.to_id) or seen.has(pair):
			errors.append("invalid or duplicate navigation link")
		elif not Drive3DTrackFrame.continuous(a.spline.frames[-1], b.spline.frames[0]):
			errors.append("discontinuous navigation link")
		seen[pair] = true
	return errors

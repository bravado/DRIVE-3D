class_name Drive3DReplaySignatures
extends RefCounted
## Trusted definition projection. Scene fingerprints are supplied by the host
## (content hashes of asset/dependencies); never resolve paths from a replay.

static func _project(value: Variant) -> Variant:
	match typeof(value):
		TYPE_STRING_NAME:
			return String(value)
		TYPE_VECTOR2:
			return [value.x, value.y]
		TYPE_VECTOR3:
			return Drive3DReplayCodec.vector(value)
		TYPE_TRANSFORM3D:
			return Drive3DReplayCodec.pose(value)
		TYPE_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var list: Array = []
			for item: Variant in value:
				list.append(_project(item))
			return list
		TYPE_OBJECT:
			if value == null or value is PackedScene:
				return null
			if value is Resource:
				var fields: Dictionary = {}
				for property: Dictionary in value.get_property_list():
					var usage: int = property["usage"]
					if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 and (usage & PROPERTY_USAGE_STORAGE) != 0:
						var key: String = property["name"]
						fields[key] = _project(value.get(key))
				return fields
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
	return null

static func definition(value: Resource, asset_signature: String = "") -> String:
	return Drive3DReplayCodec.signature([_project(value), asset_signature])

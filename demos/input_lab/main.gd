extends Control
## Visual command monitor, not a driving physics demo.

const Consumer = preload("res://demos/contracts/consumer.gd")
var clock := Drive3DSimulationClock.new()
var actor: Drive3DVehicleActor
var keyboard := Drive3DKeyboardController.new()
var gamepad := Drive3DGamepadController.new()
var touch := Drive3DTouchController.new()
var controller: Drive3DInputController
var router := Drive3DInputRouter.new()
var _source: int = 0
var _last_gear: int = 0
var _last_maneuver: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	router.name = "InputRouter"
	add_child(router)
	actor = clock.spawn(&"input_lab", Consumer.definition(), Drive3DMockDynamics.new(), keyboard)
	if actor == null:
		push_error("Input lab could not spawn mock actor")
		return
	controller = keyboard
	router.bind(controller)
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toolbar.offset_left = 12.0
	toolbar.offset_right = -12.0
	toolbar.offset_top = 12.0
	var names: Array[String] = ["Keyboard", "Gamepad", "Touch", "Pause / resume", "Reset"]
	for i: int in range(names.size()):
		var button := Button.new()
		button.text = names[i]
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toolbar.add_child(button)
		if i < 3:
			button.pressed.connect(select_source.bind(i))
		elif i == 3:
			button.pressed.connect(_toggle_pause)
		else:
			button.pressed.connect(_reset)
	resized.connect(queue_redraw)
	print("DRIVE3D_INPUT_LAB_READY")


func select_source(index: int) -> void:
	if actor == null or index < 0 or index > 2:
		return
	var options: Array[Drive3DInputController] = [keyboard, gamepad, touch]
	var next: Drive3DInputController = options[index]
	if clock.transfer_controller(&"input_lab", next):
		router.bind(next)
		controller = next
		_source = index
		_last_gear = 0
		_last_maneuver = 0
		queue_redraw()


func _toggle_pause() -> void:
	clock.set_paused(not clock.is_paused())
	router.release_inputs()
	_last_gear = 0
	_last_maneuver = 0
	queue_redraw()


func _reset() -> void:
	clock.reset(&"input_lab")
	router.release_inputs()
	_last_gear = 0
	_last_maneuver = 0
	queue_redraw()


func _physics_process(_delta: float) -> void:
	if actor == null:
		return
	if not clock.is_paused():
		clock.advance()
		var command: Drive3DDrivingCommand = controller.last_sample()
		if command.gear_request != Drive3DDrivingCommand.GearRequest.NONE:
			_last_gear = command.gear_request
		if command.assisted_request != Drive3DDrivingCommand.AssistedRequest.NONE:
			_last_maneuver = command.assisted_request
	actor.drain_events()
	queue_redraw()


func _exit_tree() -> void:
	clock.shutdown()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101b2b"))
	if actor == null or controller == null:
		return
	var font: Font = ThemeDB.fallback_font
	var fs: int = clampi(int(size.y * 0.033), 13, 24)
	var source_names: Array[String] = ["KEYBOARD", "GAMEPAD (device %d)" % gamepad.device_id, "MULTI-TOUCH"]
	var command: Drive3DDrivingCommand = controller.last_sample()
	var state: Drive3DVehicleState = actor.get_state()
	var title: String = "DRIVE-3D / INPUT LAB  |  %s  |  %s" % [
		source_names[_source], "PAUSED" if clock.is_paused() else "ACTIVE"]
	draw_string(font, Vector2(12, size.y * 0.14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var labels: Array[String] = ["Steering (+ right)", "Throttle", "Brake", "Handbrake"]
	var values: Array[float] = [command.steering, command.throttle, command.brake, command.handbrake]
	for i: int in range(labels.size()):
		var y: float = size.y * (0.19 + float(i) * 0.049)
		draw_string(font, Vector2(12, y + fs * 0.55), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		var bar := Rect2(size.x * 0.30, y, size.x * 0.49, size.y * 0.026)
		draw_rect(bar, Color("#29384e"))
		if i == 0:
			var center: float = bar.position.x + bar.size.x * 0.5
			var end: float = center + values[i] * bar.size.x * 0.5
			draw_rect(Rect2(minf(center, end), y, absf(end - center), bar.size.y), Color("#68d6ed"))
			draw_line(Vector2(center, y), Vector2(center, y + bar.size.y), Color.WHITE)
		else:
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * values[i], bar.size.y)), Color("#68d6ed"))
		draw_string(font, Vector2(size.x * 0.82, y + fs * 0.55), "%+.2f" % values[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var gear_names: Array = Drive3DDrivingCommand.GearRequest.keys()
	var maneuver_names: Array = Drive3DDrivingCommand.AssistedRequest.keys()
	draw_string(font, Vector2(12, size.y * 0.40), "Last request: %s / %s  |  Mock tick %d, Z %.2f m, %.2f m/s" % [
		gear_names[_last_gear], maneuver_names[_last_maneuver], state.tick, state.pose.origin.z, state.speed_m_s()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#c6d6ed"))
	var held: PackedStringArray = controller.active_inputs()
	var active_text: String = ", ".join(held) if not held.is_empty() else "none"
	draw_string(font, Vector2(12, size.y * 0.45), "Held: " + active_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, fs, Color("#c6d6ed"))
	if _source != 2:
		var guide: String = "WASD / arrows, Space, 1/2/3, Q/E, J/K/L/U" if _source == 0 else "Left stick, triggers, A/X/Y/B, shoulders, D-pad"
		draw_string(font, Vector2(12, size.y * 0.65), guide, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		draw_string(font, Vector2(12, size.y * 0.73), "Select Touch to display simultaneous on-screen controls.", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		return
	for action: StringName in touch.regions:
		var normalized: Rect2 = touch.regions[action]
		var rect := Rect2(normalized.position * size, normalized.size * size)
		var active: bool = false
		for token: String in held:
			if token.ends_with(":" + String(action)):
				active = true
		draw_rect(rect, Color("#247a8c") if active else Color("#29384e"))
		draw_rect(rect, Color("#8ea9c5"), false, 2.0)
		var label_text: String = String(action).replace("maneuver_", "turn ").replace("_", " ")
		draw_string(font, rect.position + Vector2(6, rect.size.y * 0.55), label_text,
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, fs, Color.WHITE)

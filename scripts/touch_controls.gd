extends CanvasLayer
class_name TouchControls
## Touch controls: LEFT virtual joystick (move/drive), RIGHT buttons:
## jump, enter car, shoot, horn, brake, radio, camera.
## Visible on phone (touch screen); hidden on desktop unless forced.
## PC: WASD, Space jump, E enter, Shift run, mouse aim, R radio/reload, F horn.

signal joystick_changed(vec: Vector2)
signal button_pressed(action: String)
# v2: brake is a HOLD, not a tap — emitted on button_down / button_up so the
# car actually brakes while the finger is down. v1 only had `pressed`, and
# main.gd's brake arm was literally `pass`, so the touch brake did nothing.
signal brake_held_changed(held: bool)

var joystick_vec: Vector2 = Vector2.ZERO
var _stick_base: Control = null
var _stick_knob: Control = null
var _stick_touch: int = -1
var _cam_touch: int = -1
var _cam_last: Vector2 = Vector2.ZERO

func _ready() -> void:
	# Show on touch devices; on desktop show too in editor for testing
	# (main.gd hides it when no touchscreen is detected at runtime).
	visible = DisplayServer.is_touchscreen_available()
	_stick_base = $LeftSide/JoystickBase
	_stick_knob = $LeftSide/JoystickBase/JoystickKnob
	_bind_button($RightSide/JumpButton, "jump")
	_bind_button($RightSide/EnterButton, "enter")
	_bind_button($RightSide/ShootButton, "shoot")
	_bind_button($RightSide/HornButton, "horn")
	_bind_button($RightSide/BrakeButton, "brake")
	_bind_button($RightSide/RadioButton, "radio")
	_bind_button($RightSide/CameraButton, "camera")
	# Brake hold wiring (see signal note above).
	($RightSide/BrakeButton as BaseButton).button_down.connect(
		func() -> void: brake_held_changed.emit(true))
	($RightSide/BrakeButton as BaseButton).button_up.connect(
		func() -> void: brake_held_changed.emit(false))

func _bind_button(btn: BaseButton, action: String) -> void:
	btn.pressed.connect(func() -> void: button_pressed.emit(action))

# v2: is this touch starting on a UI button? If so the GUI owns it — it must
# NOT also start a camera drag (v1 bug: every button tap also became a
# camera-drag touch, so tapping buttons spun the camera).
func _point_on_button(pos: Vector2) -> bool:
	for child in $RightSide.get_children():
		var btn := child as Control
		if btn != null and Rect2(btn.global_position, btn.size).has_point(pos):
			return true
	# HUD mission button lives on the sibling HUD CanvasLayer.
	var par := get_parent()
	if par == null:
		return false
	var hud := par.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		var mb := hud.get_node_or_null("TopCenter/MissionButton") as Control
		if mb != null and mb.visible and Rect2(mb.global_position, mb.size).has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		# v2: the whole bottom-left zone grabs the stick, not just the
		# 200px base — fat-finger friendly on a phone.
		var left_rect := Rect2(($LeftSide as Control).global_position,
			($LeftSide as Control).size)
		if t.pressed and _stick_touch == -1 and left_rect.has_point(t.position):
			_stick_touch = t.index
			_update_stick(t.position)
		elif not t.pressed and t.index == _stick_touch:
			_stick_touch = -1
			joystick_vec = Vector2.ZERO
			_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0
			joystick_changed.emit(joystick_vec)
		elif t.pressed and not _point_on_button(t.position):
			_cam_touch = t.index
			_cam_last = t.position
		elif not t.pressed and t.index == _cam_touch:
			_cam_touch = -1
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_update_stick(d.position)
		elif d.index == _cam_touch:
			var player := get_tree().get_first_node_in_group("player") as Player
			if player:
				player.look_yaw -= d.relative.x * 0.006
				player.rotation.y = player.look_yaw
			_cam_last = d.position

func _update_stick(pos: Vector2) -> void:
	var local := pos - _stick_base.global_position - _stick_base.size / 2.0
	var max_r := _stick_base.size.x / 2.0
	if local.length() > max_r:
		local = local.normalized() * max_r
	_stick_knob.position = (_stick_base.size - _stick_knob.size) / 2.0 + local
	joystick_vec = Vector2(local.x / max_r, local.y / max_r)
	joystick_changed.emit(joystick_vec)

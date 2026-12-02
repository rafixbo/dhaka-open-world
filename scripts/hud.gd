extends CanvasLayer
class_name HUD
## Bengali HUD: টাকা, wanted stars, health, speed (কিমি/ঘণ্টা), mission,
## time, radio station, ammo, crosshair, pause menu, busted screen.

var _money_label: Label
var _health_bar: ProgressBar
var _health_label: Label
var _speed_label: Label
var _time_label: Label
var _mission_label: Label
var _radio_label: Label
var _ammo_label: Label
var _stars_label: Label
var _crosshair: Label
var _pause_menu: Control
var _busted: Control
var _toast: Label
var _toast_timer: float = 0.0

const BN_DIGITS := ["০", "১", "২", "৩", "৪", "৫", "৬", "৭", "৮", "৯"]

static func bn_num(n: int) -> String:
	var s := str(n)
	var out := ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			out += BN_DIGITS[int(ch)]
		else:
			out += ch
	return out

func _ready() -> void:
	_money_label = $TopLeft/MoneyLabel
	_health_bar = $TopLeft/HealthBar
	_health_label = $TopLeft/HealthLabel
	_speed_label = $BottomRight/SpeedLabel
	_time_label = $TopLeft/TimeLabel
	_mission_label = $TopCenter/MissionLabel
	_radio_label = $BottomRight/RadioLabel
	_ammo_label = $BottomRight/AmmoLabel
	_stars_label = $TopRight/StarsLabel
	_crosshair = $Crosshair
	_pause_menu = $PauseMenu
	_busted = $BustedScreen
	_toast = $Toast
	_pause_menu.visible = false
	_busted.visible = false
	_toast.visible = false
	($PauseMenu/ResumeButton as Button).pressed.connect(func() -> void: set_paused(false))
	($PauseMenu/QuitButton as Button).pressed.connect(func() -> void: get_tree().quit())
	($BustedScreen/RespawnButton as Button).pressed.connect(func() -> void: get_tree().current_scene.respawn_player())
	($TopCenter/MissionButton as Button).pressed.connect(func() -> void: get_tree().current_scene.show_mission_menu())

func set_money(v: int) -> void:
	_money_label.text = "৳ " + bn_num(v)

func set_health(v: int) -> void:
	_health_bar.value = v
	_health_label.text = "স্বাস্থ্য " + bn_num(v) + "%"

func set_speed(kmh: float) -> void:
	_speed_label.text = bn_num(int(kmh)) + " কিমি/ঘণ্টা"

func set_time(hour: float, weather: String) -> void:
	var h := int(hour) % 24
	var m := int(fmod(hour, 1.0) * 60.0)
	var ampm := "সকাল"
	if h >= 12 and h < 17:
		ampm = "দুপুর"
	elif h >= 17 and h < 19:
		ampm = "সন্ধ্যা"
	elif h >= 19 or h < 5:
		ampm = "রাত"
	_time_label.text = "%s %s:%s  •  %s" % [ampm, bn_num(h % 12 if h % 12 != 0 else 12), bn_num(m), weather]

func set_stars(n: int) -> void:
	if n <= 0:
		_stars_label.text = ""
	else:
		_stars_label.text = "★".repeat(n) + "  পুলিশ খুঁজছে"

func set_mission(text: String) -> void:
	_mission_label.text = text

func set_radio(station: String, track: String, on: bool) -> void:
	_radio_label.text = ("📻 " + station + " — " + track) if on else "📻 বন্ধ"

func set_ammo(mag: int, reserve: int, weapon_name: String) -> void:
	_ammo_label.text = "%s  •  %s/%s" % [weapon_name, bn_num(mag), bn_num(reserve)]

func show_toast(text: String, seconds: float = 3.0) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_timer = seconds

func set_paused(p: bool) -> void:
	_pause_menu.visible = p
	get_tree().paused = p

func show_busted() -> void:
	_busted.visible = true

func hide_busted() -> void:
	_busted.visible = false

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.visible = false
	if Input.is_action_just_pressed("pause_game"):
		set_paused(not _pause_menu.visible)

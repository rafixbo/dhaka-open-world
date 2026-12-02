extends Control
class_name RadioUI
## In-car radio panel: station name, track, prev/next, volume slider.
## Talks to the Radio node (main scene child "Radio"). Hidden when not in a car.

var _radio: Radio = null
var _station_label: Label = null
var _track_label: Label = null

func _ready() -> void:
	_station_label = $Panel/StationLabel
	_track_label = $Panel/TrackLabel
	($Panel/PrevButton as Button).pressed.connect(_on_prev)
	($Panel/NextButton as Button).pressed.connect(_on_next)
	($Panel/PowerButton as Button).pressed.connect(_on_power)
	($Panel/VolumeSlider as HSlider).value_changed.connect(_on_volume)
	visible = false

func _process(_delta: float) -> void:
	if _radio == null:
		var main := get_tree().current_scene
		if main != null:
			_radio = main.get_node_or_null("Radio") as Radio
			if _radio != null:
				_radio.station_changed.connect(_on_station_changed)
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	visible = _radio.in_car and player != null and player.in_vehicle != null

func _on_station_changed(station: String, track: String, on: bool) -> void:
	_station_label.text = station if on else "রেডিও বন্ধ"
	_track_label.text = track if on else ""

func _on_prev() -> void:
	if _radio:
		_radio.prev_station()

func _on_next() -> void:
	if _radio:
		_radio.next_station()

func _on_power() -> void:
	if _radio:
		_radio.toggle()

func _on_volume(v: float) -> void:
	if _radio:
		_radio.set_volume(v)

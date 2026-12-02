extends Vehicle
class_name Leguna
## Tempo / Leguna — boxy minibus, traffic + drivable (cheap).
func _ready() -> void:
	max_speed = 15.0
	accel = 8.0
	vehicle_name_bn = "লেগুনা"
	plate_text = "ঢাকা মেট্রো-ঝ ২৩-৪৫৬৭"
	super._ready()

func _build_visuals() -> void:
	var body_color := Color(0.95, 0.85, 0.15)
	_box(self, Vector3(1.9, 1.7, 3.8), Vector3(0, 1.1, 0), body_color, "Body")
	_box(self, Vector3(1.92, 0.45, 3.6), Vector3(0, 1.6, 0), Color(0.15, 0.25, 0.35, 0.9), "Windows")
	_box(self, Vector3(1.9, 0.3, 0.1), Vector3(0, 1.3, -1.92), Color(0.05, 0.35, 0.15), "FrontSign")
	_box(self, Vector3(1.9, 0.1, 3.8), Vector3(0, 2.0, 0), Color(0.1, 0.5, 0.2), "Roof")
	_wheel(self, Vector3(-0.85, 0.34, -1.2))
	_wheel(self, Vector3(0.85, 0.34, -1.2))
	_wheel(self, Vector3(-0.85, 0.34, 1.2))
	_wheel(self, Vector3(0.85, 0.34, 1.2))
	_add_headlights(self, -1.95, 0.55, 0.6)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.9, 3.8)
	col.shape = shape
	col.position = Vector3(0, 1.0, 0)
	add_child(col)

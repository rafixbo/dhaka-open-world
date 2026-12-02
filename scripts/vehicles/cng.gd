extends Vehicle
class_name CNG
## Auto-rickshaw / Mishuk — 3-wheel look (2 rear + 1 front), green/yellow,
## faster than rickshaw, slower than a car. Drivable + traffic.
func _ready() -> void:
	max_speed = 16.0
	vehicle_name_bn = "সিএনজি"
	plate_text = "ঢাকা মেট্রো-থ ৩৪-৫৬৭৮"
	super._ready()

func _build_visuals() -> void:
	var green := Color(0.05, 0.55, 0.25)
	var yellow := Color(0.95, 0.80, 0.10)
	_box(self, Vector3(1.4, 0.5, 2.4), Vector3(0, 0.5, 0.3), green, "Body")
	_box(self, Vector3(1.35, 0.55, 1.5), Vector3(0, 1.0, 0.1), yellow, "Canopy")
	_box(self, Vector3(1.37, 0.4, 1.4), Vector3(0, 1.0, 0.1), Color(0.15, 0.25, 0.35, 0.85), "CanopyGlass")
	_box(self, Vector3(1.3, 0.06, 1.5), Vector3(0, 1.3, 0.1), green, "Roof")
	_box(self, Vector3(0.5, 0.4, 0.5), Vector3(0, 0.8, -0.9), Color(0.2, 0.2, 0.22), "DriverSeat")
	_box(self, Vector3(1.1, 0.4, 0.6), Vector3(0, 0.8, 0.6), Color(0.35, 0.15, 0.10), "Bench")
	_box(self, Vector3(1.3, 0.15, 0.1), Vector3(0, 0.55, -0.95), Color(0.95, 0.85, 0.05), "FrontPanel")
	_wheel(self, Vector3(-0.65, 0.28, 0.9), 0.28)
	_wheel(self, Vector3(0.65, 0.28, 0.9), 0.28)
	_wheel(self, Vector3(0, 0.28, -1.05), 0.28)
	_add_headlights(self, -1.0, 0.35, 0.55)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 1.3, 2.5)
	col.shape = shape
	col.position = Vector3(0, 0.7, 0.2)
	add_child(col)

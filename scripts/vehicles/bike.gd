extends Vehicle
class_name Bike
## Motorbike — fast, nimble, drivable + traffic.
func _ready() -> void:
	max_speed = 28.0
	accel = 16.0
	turn_speed = 2.6
	vehicle_name_bn = "বাইক"
	plate_text = "ঢাকা মেট্রো-ল ৪৫-৬৭৮৯"
	super._ready()

func _build_visuals() -> void:
	var body_color := Color(0.85, 0.15, 0.10)
	_box(self, Vector3(0.35, 0.25, 1.9), Vector3(0, 0.65, 0), body_color, "Body")
	_box(self, Vector3(0.4, 0.35, 0.7), Vector3(0, 0.85, -0.35), body_color, "Tank")
	_box(self, Vector3(0.38, 0.12, 0.8), Vector3(0, 0.78, 0.55), Color(0.1, 0.1, 0.11), "Seat")
	_box(self, Vector3(0.5, 0.05, 0.05), Vector3(0, 1.0, -0.85), Color(0.7, 0.7, 0.72), "Handlebar")
	var wf := _cyl(self, 0.32, 0.1, Vector3(0, 0.32, -0.95), Color(0.08, 0.08, 0.09), "WheelF")
	wf.rotation.z = PI / 2.0
	var wr := _cyl(self, 0.32, 0.1, Vector3(0, 0.32, 0.9), Color(0.08, 0.08, 0.09), "WheelR")
	wr.rotation.z = PI / 2.0
	_add_headlights(self, -1.0, 0.0, 0.75)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 1.0, 2.1)
	col.shape = shape
	col.position = Vector3(0, 0.6, 0)
	add_child(col)

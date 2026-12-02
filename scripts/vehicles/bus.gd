extends Vehicle
class_name Bus
## Big city bus — slow, traffic-only by default but drivable.
## Dhaka bus look: colourful stripe, destination board in Bengali.
func _ready() -> void:
	max_speed = 14.0
	accel = 6.0
	vehicle_name_bn = "বাস"
	plate_text = "ঢাকা মেট্রো-ব ১১-২২৩৩"
	super._ready()

func _build_visuals() -> void:
	var body_color := Color(0.10, 0.45, 0.75)
	_box(self, Vector3(2.5, 2.2, 9.0), Vector3(0, 1.35, 0), body_color, "Body")
	_box(self, Vector3(2.52, 0.35, 9.0), Vector3(0, 1.05, 0), Color(0.95, 0.75, 0.10), "Stripe")
	_box(self, Vector3(2.52, 0.5, 8.6), Vector3(0, 1.95, 0), Color(0.15, 0.25, 0.35, 0.9), "Windows")
	_box(self, Vector3(2.0, 0.4, 0.1), Vector3(0, 2.2, -4.52), Color(0.05, 0.05, 0.06), "DestBoard")
	var dest := Label3D.new()
	dest.text = "মতিঝিল — মিরপুর"
	dest.font_size = 64
	dest.pixel_size = 0.006
	dest.position = Vector3(0, 2.2, -4.58)
	dest.rotation.y = PI
	dest.modulate = Color(1.0, 0.85, 0.2)
	add_child(dest)
	_box(self, Vector3(2.5, 0.15, 9.0), Vector3(0, 2.5, 0), Color(0.9, 0.9, 0.92), "Roof")
	# Interior seats (visible through windows at close range).
	for i in range(6):
		_box(self, Vector3(0.9, 0.6, 0.5), Vector3(-0.6, 0.9, -3.2 + float(i) * 1.3), Color(0.25, 0.25, 0.3), "SeatRow")
		_box(self, Vector3(0.9, 0.6, 0.5), Vector3(0.6, 0.9, -3.2 + float(i) * 1.3), Color(0.25, 0.25, 0.3), "SeatRowR")
	_wheel(self, Vector3(-1.15, 0.45, -3.0), 0.45)
	_wheel(self, Vector3(1.15, 0.45, -3.0), 0.45)
	_wheel(self, Vector3(-1.15, 0.45, 3.0), 0.45)
	_wheel(self, Vector3(1.15, 0.45, 3.0), 0.45)
	_add_headlights(self, -4.55, 0.8, 0.8)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.5, 2.5, 9.0)
	col.shape = shape
	col.position = Vector3(0, 1.3, 0)
	add_child(col)

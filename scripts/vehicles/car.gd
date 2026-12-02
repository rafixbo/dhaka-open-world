extends Vehicle
class_name Car
## Sedan — player-drivable + traffic. Detailed: cabin, windows, grille, lights, mirrors.
func _build_visuals() -> void:
	var body_color := Color(0.75, 0.10, 0.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(global_position.x * 13.0 + global_position.z * 7.0)) + 5
	var palette: Array[Color] = [Color(0.75, 0.10, 0.15), Color(0.10, 0.25, 0.55), Color(0.90, 0.90, 0.92), Color(0.12, 0.12, 0.14), Color(0.85, 0.65, 0.10), Color(0.15, 0.55, 0.35)]
	body_color = palette[rng.randi_range(0, palette.size() - 1)]
	_box(self, Vector3(1.9, 0.55, 4.4), Vector3(0, 0.55, 0), body_color, "Body")
	_box(self, Vector3(1.7, 0.5, 2.2), Vector3(0, 1.05, -0.2), body_color, "Cabin")
	var glass := Color(0.15, 0.25, 0.35, 0.9)
	_box(self, Vector3(1.72, 0.42, 2.0), Vector3(0, 1.05, -0.2), glass, "Windows")
	_box(self, Vector3(1.7, 0.06, 2.2), Vector3(0, 1.32, -0.2), body_color, "Roof")
	_box(self, Vector3(1.8, 0.18, 0.15), Vector3(0, 0.62, -2.22), Color(0.15, 0.15, 0.16), "Grille")
	_box(self, Vector3(1.8, 0.12, 0.1), Vector3(0, 0.62, 2.22), Color(0.85, 0.05, 0.05), "Taillights")
	_box(self, Vector3(0.12, 0.18, 0.3), Vector3(-1.0, 1.05, 0.3), body_color, "MirrorL")
	_box(self, Vector3(0.12, 0.18, 0.3), Vector3(1.0, 1.05, 0.3), body_color, "MirrorR")
	# Seats + steering wheel visible through glass.
	_box(self, Vector3(0.55, 0.5, 0.5), Vector3(-0.4, 0.95, 0.3), Color(0.2, 0.2, 0.22), "SeatL")
	_box(self, Vector3(0.55, 0.5, 0.5), Vector3(0.4, 0.95, 0.3), Color(0.2, 0.2, 0.22), "SeatR")
	var sw := _cyl(self, 0.22, 0.05, Vector3(0.4, 1.05, 0.75), Color(0.1, 0.1, 0.1), "Steering")
	sw.rotation.x = 1.1
	_wheel(self, Vector3(-0.85, 0.34, -1.45))
	_wheel(self, Vector3(0.85, 0.34, -1.45))
	_wheel(self, Vector3(-0.85, 0.34, 1.45))
	_wheel(self, Vector3(0.85, 0.34, 1.45))
	_add_headlights(self, -2.25, 0.6, 0.65)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.3, 4.4)
	col.shape = shape
	col.position = Vector3(0, 0.7, 0)
	add_child(col)

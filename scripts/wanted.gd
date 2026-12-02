extends Node
class_name WantedSystem
## Wanted 0-5 stars. Bengali label "পুলিশ খুঁজছে".
## Decays when out of sight / hiding; shooting / stealing raises it.

signal stars_changed(stars: int)

var stars: int = 0
var _decay_timer: float = 0.0
var _hidden_timer: float = 0.0

func add_stars(n: int) -> void:
	stars = mini(5, stars + n)
	stars_changed.emit(stars)
	_decay_timer = 0.0

func set_stars(n: int) -> void:
	stars = clampi(n, 0, 5)
	stars_changed.emit(stars)

func clear() -> void:
	set_stars(0)

func _process(delta: float) -> void:
	if stars <= 0:
		return
	var police_near := false
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		for p in get_tree().get_nodes_in_group("police"):
			if (p as Node3D).global_position.distance_to(player.global_position) < 25.0:
				police_near = true
				break
	if police_near:
		_decay_timer = 0.0
		_hidden_timer = 0.0
		return
	# Out of sight: decay after a hiding grace period.
	_hidden_timer += delta
	if _hidden_timer > 8.0:
		_decay_timer += delta
		if _decay_timer > 6.0:
			_decay_timer = 0.0
			add_stars(-1)

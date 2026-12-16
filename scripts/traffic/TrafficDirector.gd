class_name TrafficDirector
extends Node

## Coordinates traffic agents and blind-spot hazards, broadcasting player horn
## alerts and reporting blind-spot survival events to the Riding Coach.

@export var bike_body: MotorcycleBody

var agents: Array[TrafficAgent] = []
var hazards: Array[GaliHazardAI] = []
var _horn_cooldown: float = 0.0


func register_agent(a: TrafficAgent) -> void:
	if not agents.has(a):
		agents.append(a)


func register_hazard(h: GaliHazardAI) -> void:
	if not hazards.has(h):
		hazards.append(h)
		h.hazard_evaded_safely.connect(_on_hazard_evaded)
		h.hazard_surprise_triggered.connect(_on_hazard_surprise)


func clear_all() -> void:
	agents.clear()
	hazards.clear()


func _process(delta: float) -> void:
	if bike_body == null:
		return
	if _horn_cooldown > 0.0:
		_horn_cooldown -= delta

	if bike_body.horn_pressed and _horn_cooldown <= 0.0:
		_horn_cooldown = 0.25
		for a in agents:
			if is_instance_valid(a):
				a.notify_player_horn(bike_body.global_position)
		for h in hazards:
			if is_instance_valid(h):
				h.notify_horn(bike_body.global_position)


func _on_hazard_evaded(_hname: String) -> void:
	if bike_body != null:
		bike_body.coach_feedback.emit("blind_spot_horn_ok", "Good defensive horn! Blind-spot hazard paused safely.")


func _on_hazard_surprise(_hname: String) -> void:
	if bike_body != null and bike_body.speed_kmh > 18.0:
		bike_body.coach_feedback.emit("blind_spot_surprise", "Sudden pop-out! Brake progressively (70% Front + 30% Rear) & pull Clutch!")
		bike_body.riding_fault.emit("blind_spot_no_horn", {"speed_kmh": bike_body.speed_kmh})

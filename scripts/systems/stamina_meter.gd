extends RefCounted
class_name StaminaMeter

# A small drain/regen resource meter. Reusable shape for any timed resource
# (glide stamina here; Courage meter in §14.2 later can mirror it).

var max_value: float = 100.0
var current: float = 100.0

func drain(amount: float) -> void:
	if amount <= 0.0:
		return
	current = max(0.0, current - amount)

func regen(amount: float) -> void:
	if amount <= 0.0:
		return
	current = min(max_value, current + amount)

func is_depleted() -> bool:
	return current <= 0.0

func is_full() -> bool:
	return current >= max_value

func refill() -> void:
	current = max_value

func get_ratio() -> float:
	if max_value <= 0.0:
		return 0.0
	return current / max_value

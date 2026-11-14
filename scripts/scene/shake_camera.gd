## Камера стола с тряской (h_offset / v_offset, затухание к концу).
extends Camera3D

var _strength := 0.0
var _duration := 0.0
var _left := 0.0

func shake(strength: float = 0.08, duration: float = 0.3) -> void:
	_strength = maxf(_strength * (_left / maxf(_duration, 0.001)), strength)
	_duration = duration
	_left = duration

func _process(delta: float) -> void:
	if _left <= 0.0:
		h_offset = 0.0
		v_offset = 0.0
		return
	_left -= delta
	var k := _strength * clampf(_left / _duration, 0.0, 1.0)
	h_offset = randf_range(-k, k)
	v_offset = randf_range(-k, k)

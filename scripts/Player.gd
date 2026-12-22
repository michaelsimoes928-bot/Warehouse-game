class_name Player
extends CharacterBody2D

signal arrived_at_target
signal state_changed

@export var base_move_speed: float = 260.0
@export var cart_empty_speed_multiplier: float = 0.82
@export var cart_max_load_penalty: float = 0.27
@export var manual_carry_max_penalty: float = 0.22
@export var max_carry_weight: float = 24.0
@export var interact_range: float = 125.0
@export var arrival_threshold: float = 6.0
@export var gravity: float = 980.0
@export var min_x: float = 48.0
@export var max_x: float = 1232.0

var held_box: WarehouseBox = null
var pushed_cart: PushCart = null
var cart_attach_side: int = 1
var facing_dir: int = 1
var target_x: float = 0.0
var has_move_target: bool = false
var controls_enabled: bool = true

@onready var hold_point: Marker2D = $HoldPoint
@onready var facing_rect: ColorRect = $FacingRect


func _ready() -> void:
	target_x = global_position.x
	_update_facing_visuals()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	else:
		velocity.y = 0.0

	if controls_enabled and has_move_target:
		var dx: float = target_x - global_position.x
		if absf(dx) <= arrival_threshold:
			velocity.x = 0.0
			has_move_target = false
			arrived_at_target.emit()
		else:
			facing_dir = 1 if dx > 0.0 else -1
			_update_facing_visuals()
			var move_speed: float = get_current_move_speed()
			var max_step_speed: float = absf(dx) / maxf(delta, 0.001)
			velocity.x = signf(dx) * minf(move_speed, max_step_speed)
	else:
		velocity.x = 0.0

	move_and_slide()

	global_position.x = clampf(global_position.x, _get_effective_min_x(), _get_effective_max_x())

	if held_box != null:
		held_box.global_position = hold_point.global_position

	if pushed_cart != null:
		pushed_cart.sync_with_player(global_position.x, cart_attach_side, 84.0, 1196.0)


func apply_upgrades(speed_level: int, strength_level: int) -> void:
	base_move_speed = 260.0 + float(maxi(speed_level - 1, 0)) * 40.0
	max_carry_weight = 24.0 + float(maxi(strength_level - 1, 0)) * 8.0
	state_changed.emit()


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		stop_movement()


func get_current_move_speed() -> float:
	if pushed_cart != null:
		var load_ratio: float = pushed_cart.get_load_ratio()
		var speed_multiplier: float = clampf(
			cart_empty_speed_multiplier - load_ratio * cart_max_load_penalty,
			0.50,
			cart_empty_speed_multiplier
		)
		return base_move_speed * speed_multiplier
	if held_box != null and max_carry_weight > 0.0:
		var carry_ratio: float = clampf(held_box.weight / max_carry_weight, 0.0, 1.0)
		var carry_multiplier: float = clampf(1.0 - carry_ratio * manual_carry_max_penalty, 0.72, 1.0)
		return base_move_speed * carry_multiplier
	return base_move_speed


func move_to(world_x: float) -> void:
	if not controls_enabled:
		return
	target_x = clampf(world_x, _get_effective_min_x(), _get_effective_max_x())
	has_move_target = true


func stop_movement() -> void:
	has_move_target = false
	velocity.x = 0.0


func is_holding_box() -> bool:
	return held_box != null


func is_pushing_cart() -> bool:
	return pushed_cart != null


func get_held_weight() -> float:
	return held_box.weight if held_box != null else 0.0


func is_within_interact_range(world_x: float) -> bool:
	return absf(global_position.x - world_x) <= interact_range


func contains_point(world_pos: Vector2) -> bool:
	var bounds := Rect2(-24.0, -46.0, 48.0, 90.0)
	return bounds.has_point(world_pos - global_position)


func can_pick_up_box(box: WarehouseBox) -> Dictionary:
	if is_pushing_cart():
		return {
			"ok": false,
			"reason": "Release the push cart first before picking up a box manually.",
		}
	if is_holding_box():
		return {
			"ok": false,
			"reason": "Already holding a box. Place or drop it first.",
		}
	if box.weight > max_carry_weight:
		return {
			"ok": false,
			"reason": "Box %s (%.0f kg) exceeds manual carry limit (%.0f kg)." % [
				box.box_id,
				box.weight,
				max_carry_weight,
			],
		}
	return {"ok": true, "reason": ""}


func equip_box(box: WarehouseBox) -> void:
	held_box = box
	box.set_location(WarehouseBox.Location.HELD)
	box.global_position = hold_point.global_position
	state_changed.emit()


func release_held_box() -> WarehouseBox:
	var box: WarehouseBox = held_box
	held_box = null
	state_changed.emit()
	return box


func attach_cart(cart: PushCart) -> void:
	pushed_cart = cart
	var dx: float = cart.global_position.x - global_position.x
	if absf(dx) < 8.0:
		cart_attach_side = facing_dir
	else:
		cart_attach_side = 1 if dx > 0.0 else -1
	facing_dir = cart_attach_side
	_update_facing_visuals()
	cart.set_attached(true)
	cart.sync_with_player(global_position.x, cart_attach_side, 84.0, 1196.0)
	state_changed.emit()


func release_cart() -> void:
	if pushed_cart == null:
		return
	pushed_cart.set_attached(false)
	pushed_cart = null
	state_changed.emit()


func _get_effective_min_x() -> float:
	if pushed_cart != null and cart_attach_side < 0:
		return maxf(min_x, 84.0 + pushed_cart.player_follow_offset_x)
	return min_x


func _get_effective_max_x() -> float:
	if pushed_cart != null and cart_attach_side > 0:
		return minf(max_x, 1196.0 - pushed_cart.player_follow_offset_x)
	return max_x


func _update_facing_visuals() -> void:
	if hold_point != null:
		hold_point.position = Vector2(36.0 * float(facing_dir), -14.0)
	if facing_rect != null:
		facing_rect.offset_left = 10.0 if facing_dir > 0 else -18.0
		facing_rect.offset_right = 18.0 if facing_dir > 0 else -10.0

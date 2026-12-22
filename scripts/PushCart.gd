class_name PushCart
extends Area2D

signal contents_changed

const SLOT_OFFSETS: Array[Vector2] = [
	Vector2(-34.0, -36.0),
	Vector2(34.0, -36.0),
	Vector2(-34.0, -84.0),
	Vector2(34.0, -84.0),
	Vector2(-34.0, -132.0),
	Vector2(34.0, -132.0),
]

@export var max_weight: float = 45.0
@export var max_boxes: int = 3
@export var player_follow_offset_x: float = 92.0
@export var cart_bounds: Rect2 = Rect2(-78.0, -156.0, 156.0, 176.0)

var boxes: Array[WarehouseBox] = []
var is_attached: bool = false

@onready var deck_rect: ColorRect = $DeckRect
@onready var handle_rect: ColorRect = $HandleRect
@onready var cart_label: Label = $CartLabel


func _ready() -> void:
	_update_visuals()


func apply_upgrade(cart_level: int) -> void:
	var extra_levels: int = maxi(cart_level - 1, 0)
	max_weight = 45.0 + float(extra_levels) * 15.0
	max_boxes = mini(3 + extra_levels, SLOT_OFFSETS.size())
	_update_visuals()
	contents_changed.emit()


func get_total_weight() -> float:
	var total: float = 0.0
	for box: WarehouseBox in boxes:
		total += box.weight
	return total


func get_load_ratio() -> float:
	if max_weight <= 0.0:
		return 0.0
	return clampf(get_total_weight() / max_weight, 0.0, 1.0)


func can_accept_box(box: WarehouseBox) -> Dictionary:
	var slot_cap: int = mini(max_boxes, SLOT_OFFSETS.size())
	if boxes.size() >= slot_cap:
		return {
			"ok": false,
			"reason": "Push cart is full (%d/%d boxes)." % [boxes.size(), slot_cap],
		}
	var projected_weight: float = get_total_weight() + box.weight
	if projected_weight > max_weight:
		return {
			"ok": false,
			"reason": "Too heavy for push cart (%.0f / %.0f kg max)." % [projected_weight, max_weight],
		}
	return {"ok": true, "reason": ""}


func add_box(box: WarehouseBox) -> bool:
	var check: Dictionary = can_accept_box(box)
	if not check.ok:
		return false
	boxes.append(box)
	box.set_location(WarehouseBox.Location.CART)
	layout_boxes()
	_update_visuals()
	contents_changed.emit()
	return true


func remove_box(box: WarehouseBox) -> bool:
	var idx: int = boxes.find(box)
	if idx == -1:
		return false
	boxes.remove_at(idx)
	layout_boxes()
	_update_visuals()
	contents_changed.emit()
	return true


func layout_boxes() -> void:
	for i: int in range(boxes.size()):
		if i < SLOT_OFFSETS.size():
			boxes[i].global_position = global_position + SLOT_OFFSETS[i]


func set_attached(attached: bool) -> void:
	is_attached = attached
	_update_visuals()


func sync_with_player(player_x: float, attach_side: int, min_x: float, max_x: float) -> void:
	global_position.x = clampf(player_x + float(attach_side) * player_follow_offset_x, min_x, max_x)
	layout_boxes()


func contains_point(world_pos: Vector2) -> bool:
	return cart_bounds.has_point(world_pos - global_position)


func _update_visuals() -> void:
	if deck_rect != null:
		deck_rect.color = Color(0.24, 0.72, 0.78, 1.0) if is_attached else Color(0.86, 0.56, 0.16, 1.0)
	if handle_rect != null:
		handle_rect.color = Color(0.45, 0.90, 0.95, 1.0) if is_attached else Color(0.68, 0.72, 0.78, 1.0)
	if cart_label != null:
		var state_suffix: String = " [PUSHING]" if is_attached else ""
		cart_label.text = "Cart %.0f/%.0f kg (%d/%d)%s" % [
			get_total_weight(),
			max_weight,
			boxes.size(),
			max_boxes,
			state_suffix,
		]

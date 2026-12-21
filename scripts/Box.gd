class_name WarehouseBox
extends Area2D

enum Location {
	INBOUND_PALLET,
	HELD,
	CART,
	SHELF,
	OUTBOUND,
	FLOOR,
}

@export var box_id: String = "B1"
@export var min_weight: float = 8.0
@export var max_weight: float = 22.0
@export var randomize_on_ready: bool = true
@export var weight: float = 10.0
@export var box_size: Vector2 = Vector2(64.0, 48.0)

var location: Location = Location.INBOUND_PALLET
var shelf_slot_index: int = -1
var outbound_slot_index: int = -1

@onready var border_rect: ColorRect = $BorderRect
@onready var fill_rect: ColorRect = $FillRect
@onready var weight_label: Label = $WeightLabel


func _ready() -> void:
	if randomize_on_ready:
		randomize_weight()
	update_visuals()


func randomize_weight() -> void:
	var low: int = int(round(minf(min_weight, max_weight)))
	var high: int = int(round(maxf(min_weight, max_weight)))
	weight = float(randi_range(low, high))


func set_location(new_location: Location) -> void:
	if location != new_location:
		if location == Location.SHELF:
			shelf_slot_index = -1
		if location == Location.OUTBOUND:
			outbound_slot_index = -1
	location = new_location
	match location:
		Location.HELD:
			z_index = 20
		Location.CART:
			z_index = 12
		_:
			z_index = 10
	update_visuals()


func contains_point(world_pos: Vector2) -> bool:
	var half_size: Vector2 = box_size * 0.5
	var local_pos: Vector2 = world_pos - global_position
	return absf(local_pos.x) <= half_size.x and absf(local_pos.y) <= half_size.y


func has_box_above(all_boxes: Array[WarehouseBox]) -> bool:
	if location != Location.INBOUND_PALLET:
		return false
	for other: WarehouseBox in all_boxes:
		if other == self or other.location != Location.INBOUND_PALLET:
			continue
		var overlaps_horizontally: bool = absf(other.global_position.x - global_position.x) < (box_size.x * 0.8)
		var is_directly_above: bool = other.global_position.y < (global_position.y - 2.0)
		if overlaps_horizontally and is_directly_above:
			return true
	return false


func update_visuals(is_blocked: bool = false) -> void:
	if weight_label != null:
		weight_label.text = "%s\n%d kg" % [box_id, int(round(weight))]
	if fill_rect != null:
		var weight_t: float = clampf((weight - min_weight) / maxf(max_weight - min_weight, 1.0), 0.0, 1.0)
		var light_tan := Color(0.84, 0.70, 0.49, 1.0)
		var heavy_brown := Color(0.62, 0.42, 0.25, 1.0)
		fill_rect.color = light_tan.lerp(heavy_brown, weight_t)
	if border_rect != null:
		if location == Location.HELD:
			border_rect.color = Color(0.98, 0.85, 0.25, 1.0)
		elif is_blocked:
			border_rect.color = Color(0.75, 0.24, 0.24, 1.0)
		else:
			border_rect.color = Color(0.22, 0.16, 0.10, 1.0)

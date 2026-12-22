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

enum SkuType {
	RED,
	BLUE,
	GREEN,
	GOLD,
}

const SKU_DATA: Dictionary = {
	SkuType.RED: {
		"code": "RED",
		"name": "Tools",
		"color": Color(0.84, 0.29, 0.29, 1.0),
		"heavy_color": Color(0.68, 0.18, 0.22, 1.0),
		"min_w": 11.0,
		"max_w": 20.0,
	},
	SkuType.BLUE: {
		"code": "BLU",
		"name": "Tech",
		"color": Color(0.25, 0.54, 0.90, 1.0),
		"heavy_color": Color(0.16, 0.38, 0.74, 1.0),
		"min_w": 8.0,
		"max_w": 16.0,
	},
	SkuType.GREEN: {
		"code": "GRN",
		"name": "Food",
		"color": Color(0.24, 0.66, 0.42, 1.0),
		"heavy_color": Color(0.15, 0.50, 0.30, 1.0),
		"min_w": 8.0,
		"max_w": 18.0,
	},
	SkuType.GOLD: {
		"code": "GLD",
		"name": "Parts",
		"color": Color(0.85, 0.64, 0.18, 1.0),
		"heavy_color": Color(0.68, 0.48, 0.10, 1.0),
		"min_w": 12.0,
		"max_w": 21.0,
	},
}

@export var box_id: String = "B1"
@export var sku: SkuType = SkuType.RED
@export var min_weight: float = 8.0
@export var max_weight: float = 21.0
@export var randomize_on_ready: bool = true
@export var weight: float = 12.0
@export var box_size: Vector2 = Vector2(64.0, 48.0)

var location: Location = Location.INBOUND_PALLET
var shelf_slot_index: int = -1
var outbound_slot_index: int = -1
var is_heavy_bonus: bool = false
var shelved_bonus_claimed: bool = false

@onready var border_rect: ColorRect = $BorderRect
@onready var fill_rect: ColorRect = $FillRect
@onready var weight_label: Label = $WeightLabel


static func get_sku_code(sku_type: SkuType) -> String:
	return SKU_DATA[sku_type]["code"]


static func get_sku_color(sku_type: SkuType) -> Color:
	return SKU_DATA[sku_type]["color"]


func _ready() -> void:
	if randomize_on_ready:
		randomize_weight()
	update_visuals()


func configure(p_id: String, p_sku: SkuType, p_weight: float, p_heavy_bonus: bool = false) -> void:
	box_id = p_id
	sku = p_sku
	weight = p_weight
	is_heavy_bonus = p_heavy_bonus
	randomize_on_ready = false
	update_visuals()


func randomize_weight() -> void:
	var info: Dictionary = SKU_DATA[sku]
	var low: int = int(round(info["min_w"]))
	var high: int = int(round(info["max_w"]))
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
	var info: Dictionary = SKU_DATA[sku]
	var code: String = info["code"]
	var heavy_tag: String = "★" if is_heavy_bonus else ""
	if weight_label != null:
		weight_label.text = "%s%s\n%d kg" % [code, heavy_tag, int(round(weight))]
	if fill_rect != null:
		fill_rect.color = info["heavy_color"] if is_heavy_bonus else info["color"]
	if border_rect != null:
		if location == Location.HELD:
			border_rect.color = Color(0.98, 0.92, 0.30, 1.0)
		elif is_blocked:
			border_rect.color = Color(0.92, 0.16, 0.16, 1.0)
		elif is_heavy_bonus:
			border_rect.color = Color(0.98, 0.80, 0.25, 1.0)
		else:
			border_rect.color = Color(0.14, 0.15, 0.18, 1.0)

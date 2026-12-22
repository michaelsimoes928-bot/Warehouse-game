class_name WarehouseShelf
extends Node2D

signal contents_changed

@export var slot_size: Vector2 = Vector2(72.0, 56.0)

var slots: Array[Area2D] = []
var slot_boxes: Array[WarehouseBox] = []

@onready var slots_root: Node2D = $Slots


func _ready() -> void:
	slots.clear()
	slot_boxes.clear()
	for child: Node in slots_root.get_children():
		if child is Area2D:
			slots.append(child as Area2D)
			slot_boxes.append(null)
	refresh_slot_visuals()


func get_slot_at_point(world_pos: Vector2) -> int:
	var half_size: Vector2 = slot_size * 0.5
	for i: int in range(slots.size()):
		var local_pos: Vector2 = world_pos - slots[i].global_position
		if absf(local_pos.x) <= half_size.x and absf(local_pos.y) <= half_size.y:
			return i
	return -1


func get_slot_world_position(slot_index: int) -> Vector2:
	if slot_index < 0 or slot_index >= slots.size():
		return global_position
	return slots[slot_index].global_position


func is_slot_empty(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= slot_boxes.size():
		return false
	return slot_boxes[slot_index] == null


func place_box(slot_index: int, box: WarehouseBox) -> bool:
	if not is_slot_empty(slot_index):
		return false
	slot_boxes[slot_index] = box
	box.set_location(WarehouseBox.Location.SHELF)
	box.shelf_slot_index = slot_index
	box.global_position = slots[slot_index].global_position
	refresh_slot_visuals()
	contents_changed.emit()
	return true


func remove_box(box: WarehouseBox) -> bool:
	var idx: int = slot_boxes.find(box)
	if idx == -1:
		return false
	slot_boxes[idx] = null
	box.shelf_slot_index = -1
	refresh_slot_visuals()
	contents_changed.emit()
	return true


func get_stocked_skus() -> Array[WarehouseBox.SkuType]:
	var result: Array[WarehouseBox.SkuType] = []
	for box: WarehouseBox in slot_boxes:
		if box != null:
			result.append(box.sku)
	return result


func refresh_slot_visuals() -> void:
	for i: int in range(slots.size()):
		var highlight: ColorRect = slots[i].get_node_or_null("Highlight") as ColorRect
		if highlight == null:
			continue
		if slot_boxes[i] == null:
			highlight.color = Color(0.28, 0.50, 0.72, 0.30)
		else:
			highlight.color = Color(0.20, 0.24, 0.28, 0.18)

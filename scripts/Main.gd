extends Node2D

const FLOOR_SURFACE_Y: float = 600.0
const OUTBOUND_SLOTS: Array[Vector2] = [
	Vector2(1015.0, 576.0),
	Vector2(1090.0, 576.0),
	Vector2(1165.0, 576.0),
]

var boxes: Array[WarehouseBox] = []
var outbound_boxes: Array[WarehouseBox] = [null, null, null]
var pending_action: Callable = Callable()
var status_message: String = "Click the top inbound box to pick it up, or click the floor to walk."

@onready var player: Player = $Player
@onready var push_cart: PushCart = $PushCart
@onready var shelf: WarehouseShelf = $Shelf
@onready var boxes_container: Node2D = $Boxes
@onready var outbound_zone_rect: ColorRect = $OutboundDockZone/ZoneRect
@onready var walk_marker: ColorRect = $WalkMarker

@onready var stats_label: Label = $HUD/TopPanel/MarginContainer/VBoxContainer/TopRow/StatsLabel
@onready var status_label: Label = $HUD/TopPanel/MarginContainer/VBoxContainer/StatusLabel
@onready var release_cart_button: Button = $HUD/TopPanel/MarginContainer/VBoxContainer/TopRow/ButtonRow/ReleaseCartButton
@onready var drop_box_button: Button = $HUD/TopPanel/MarginContainer/VBoxContainer/TopRow/ButtonRow/DropBoxButton


func _ready() -> void:
	boxes.clear()
	for child: Node in boxes_container.get_children():
		if child is WarehouseBox:
			boxes.append(child as WarehouseBox)

	player.arrived_at_target.connect(_on_player_arrived)
	player.state_changed.connect(_refresh_ui)
	push_cart.contents_changed.connect(_refresh_ui)
	shelf.contents_changed.connect(_refresh_ui)
	release_cart_button.pressed.connect(_on_release_cart_pressed)
	drop_box_button.pressed.connect(_on_drop_box_pressed)

	walk_marker.visible = false
	_refresh_box_visuals()
	_refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return

	var click_pos: Vector2 = get_global_mouse_position()
	get_viewport().set_input_as_handled()
	_handle_world_click(click_pos)


func _handle_world_click(click_pos: Vector2) -> void:
	if player.is_holding_box():
		if push_cart.contains_point(click_pos):
			_queue_or_execute(push_cart.global_position.x, _try_load_held_box_onto_cart)
			return

		var slot_index: int = shelf.get_slot_at_point(click_pos)
		if slot_index != -1:
			var slot_x: float = shelf.get_slot_world_position(slot_index).x
			_queue_or_execute(slot_x, _try_place_held_box_on_shelf.bind(slot_index))
			return

		if _is_point_in_outbound_zone(click_pos):
			_queue_or_execute(1090.0, _try_place_held_box_on_outbound)
			return

		_walk_to_floor(click_pos.x)
		return

	var clicked_box: WarehouseBox = _get_box_at_point(click_pos)
	if clicked_box != null:
		if player.is_pushing_cart():
			_set_status("Release the push cart first before picking up a box manually.")
			return
		_queue_or_execute(clicked_box.global_position.x, _try_pick_up_box.bind(clicked_box))
		return

	if push_cart.contains_point(click_pos):
		if player.is_pushing_cart():
			_set_status("Already pushing the cart. Click 'Release Cart' to let go.")
			return
		_queue_or_execute(push_cart.global_position.x, _try_grab_cart)
		return

	_walk_to_floor(click_pos.x)


func _walk_to_floor(world_x: float) -> void:
	pending_action = Callable()
	player.move_to(world_x)
	walk_marker.position = Vector2(player.target_x - 6.0, FLOOR_SURFACE_Y - 4.0)
	walk_marker.visible = true


func _queue_or_execute(target_x: float, action: Callable) -> void:
	if player.is_within_interact_range(target_x):
		pending_action = Callable()
		player.stop_movement()
		walk_marker.visible = false
		action.call()
	else:
		pending_action = action
		walk_marker.visible = false
		player.move_to(target_x)


func _on_player_arrived() -> void:
	walk_marker.visible = false
	if pending_action.is_valid():
		var action: Callable = pending_action
		pending_action = Callable()
		action.call()


func _get_box_at_point(world_pos: Vector2) -> WarehouseBox:
	for i: int in range(boxes.size() - 1, -1, -1):
		var box: WarehouseBox = boxes[i]
		if box == player.held_box:
			continue
		if box.contains_point(world_pos):
			return box
	return null


func _is_point_in_outbound_zone(world_pos: Vector2) -> bool:
	return outbound_zone_rect.get_global_rect().has_point(world_pos)


func _try_pick_up_box(box: WarehouseBox) -> void:
	var check: Dictionary = player.can_pick_up_box(box)
	if not check.ok:
		_set_status(check.reason)
		return

	if box.location == WarehouseBox.Location.INBOUND_PALLET and box.has_box_above(boxes):
		_set_status("Blocked! %s is under another box on the inbound pallet. Pick the top box first." % box.box_id)
		return

	match box.location:
		WarehouseBox.Location.CART:
			push_cart.remove_box(box)
		WarehouseBox.Location.SHELF:
			shelf.remove_box(box)
		WarehouseBox.Location.OUTBOUND:
			_remove_from_outbound(box)
		_:
			pass

	player.equip_box(box)
	_refresh_box_visuals()
	_set_status("Picked up %s (%.0f kg). Click the cart, a shelf slot, or outbound dock to place it." % [
		box.box_id,
		box.weight,
	])


func _try_load_held_box_onto_cart() -> void:
	if not player.is_holding_box():
		return
	var box: WarehouseBox = player.held_box
	var check: Dictionary = push_cart.can_accept_box(box)
	if not check.ok:
		_set_status(check.reason)
		return
	player.release_held_box()
	push_cart.add_box(box)
	_refresh_box_visuals()
	_set_status("Loaded %s (%.0f kg) onto push cart. Click cart to push it." % [box.box_id, box.weight])


func _try_place_held_box_on_shelf(slot_index: int) -> void:
	if not player.is_holding_box():
		return
	if not shelf.is_slot_empty(slot_index):
		_set_status("That shelf slot is already occupied.")
		return
	var box: WarehouseBox = player.release_held_box()
	shelf.place_box(slot_index, box)
	_refresh_box_visuals()
	_set_status("Placed %s (%.0f kg) on shelf slot %d." % [box.box_id, box.weight, slot_index + 1])


func _try_place_held_box_on_outbound() -> void:
	if not player.is_holding_box():
		return
	var free_index: int = outbound_boxes.find(null)
	if free_index == -1:
		_set_status("Outbound dock staging pad is full.")
		return
	var box: WarehouseBox = player.release_held_box()
	outbound_boxes[free_index] = box
	box.set_location(WarehouseBox.Location.OUTBOUND)
	box.outbound_slot_index = free_index
	box.global_position = OUTBOUND_SLOTS[free_index]
	_refresh_box_visuals()
	_set_status("Staged %s (%.0f kg) at the outbound dock." % [box.box_id, box.weight])


func _remove_from_outbound(box: WarehouseBox) -> void:
	var idx: int = outbound_boxes.find(box)
	if idx != -1:
		outbound_boxes[idx] = null
	box.outbound_slot_index = -1


func _try_grab_cart() -> void:
	if player.is_holding_box():
		_set_status("Place or drop your held box before pushing the cart.")
		return
	if player.is_pushing_cart():
		return
	player.attach_cart(push_cart)
	_set_status("Pushing cart (%.0f/%.0f kg). Click floor to move; click 'Release Cart' to pick up boxes." % [
		push_cart.get_total_weight(),
		push_cart.max_weight,
	])


func _on_release_cart_pressed() -> void:
	if not player.is_pushing_cart():
		return
	pending_action = Callable()
	player.release_cart()
	_set_status("Released push cart. You can now pick up boxes manually.")


func _on_drop_box_pressed() -> void:
	if not player.is_holding_box():
		return
	pending_action = Callable()
	var box: WarehouseBox = player.release_held_box()
	box.set_location(WarehouseBox.Location.FLOOR)
	var drop_x: float = clampf(player.global_position.x + float(player.facing_dir) * 48.0, 64.0, 1216.0)
	box.global_position = Vector2(drop_x, FLOOR_SURFACE_Y - box.box_size.y * 0.5)
	_refresh_box_visuals()
	_set_status("Dropped %s on the floor." % box.box_id)


func _refresh_box_visuals() -> void:
	for box: WarehouseBox in boxes:
		var blocked: bool = box.location == WarehouseBox.Location.INBOUND_PALLET and box.has_box_above(boxes)
		box.update_visuals(blocked)


func _set_status(message: String) -> void:
	status_message = message
	_refresh_ui()


func _refresh_ui() -> void:
	if stats_label != null:
		var held_text: String = "None (0/%.0f kg)" % player.max_carry_weight
		if player.is_holding_box():
			held_text = "%s (%.0f/%.0f kg)" % [
				player.held_box.box_id,
				player.get_held_weight(),
				player.max_carry_weight,
			]
		var cart_state: String = "Pushing" if player.is_pushing_cart() else "Released"
		stats_label.text = "Held: %s  |  Cart: %.0f/%.0f kg (%s)  |  Speed: %.0f px/s" % [
			held_text,
			push_cart.get_total_weight(),
			push_cart.max_weight,
			cart_state,
			player.get_current_move_speed(),
		]
	if status_label != null:
		status_label.text = status_message
	if release_cart_button != null:
		release_cart_button.disabled = not player.is_pushing_cart()
	if drop_box_button != null:
		drop_box_button.disabled = not player.is_holding_box()

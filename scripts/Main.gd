extends Node2D

const BOX_SCENE: PackedScene = preload("res://scenes/Box.tscn")

const FLOOR_SURFACE_Y: float = 600.0
const SHIFT_DURATION_BASE: float = 90.0
const INBOUND_COLUMNS: Array[float] = [140.0, 212.0]
const INBOUND_ROW_YS: Array[float] = [556.0, 508.0, 460.0]
const OUTBOUND_SLOTS: Array[Vector2] = [
	Vector2(1015.0, 576.0),
	Vector2(1090.0, 576.0),
	Vector2(1165.0, 576.0),
]

const MAX_UPGRADE_LEVEL: int = 4
const SPEED_COSTS: Array[int] = [0, 60, 100, 150]
const STRENGTH_COSTS: Array[int] = [0, 75, 120, 175]
const CART_COSTS: Array[int] = [0, 90, 140, 200]
const SHELVING_BONUS_CASH: int = 5
const DELIVERY_COOLDOWN_SECONDS: float = 5.0

var boxes: Array[WarehouseBox] = []
var outbound_boxes: Array[WarehouseBox] = [null, null, null]
var pending_action: Callable = Callable()
var status_message: String = "Fulfill active orders at the Outbound Dock! Organize extra boxes on the shelf."

var shift_number: int = 1
var shift_time_left: float = SHIFT_DURATION_BASE
var shift_active: bool = false
var cash: int = 0
var score: int = 0
var shift_earnings: int = 0
var shift_orders_completed: int = 0
var shift_orders_missed: int = 0
var total_orders_completed: int = 0

var speed_level: int = 1
var strength_level: int = 1
var cart_level: int = 1

var next_box_seq: int = 1
var auto_delivery_timer: float = 14.0
var manual_delivery_cooldown: float = 0.0
var outbound_flash_timer: float = 0.0
var _is_checking_staged: bool = false

var order_card_widgets: Array[Dictionary] = []

@onready var order_manager: OrderManager = $OrderManager
@onready var player: Player = $Player
@onready var push_cart: PushCart = $PushCart
@onready var shelf: WarehouseShelf = $Shelf
@onready var boxes_container: Node2D = $Boxes
@onready var outbound_zone_rect: ColorRect = $OutboundDockZone/ZoneRect
@onready var walk_marker: ColorRect = $WalkMarker

@onready var shift_label: Label = $HUD/TopPanel/MarginContainer/VBoxContainer/ShiftRow/ShiftLabel
@onready var stats_label: Label = $HUD/TopPanel/MarginContainer/VBoxContainer/StatsLabel
@onready var status_label: Label = $HUD/TopPanel/MarginContainer/VBoxContainer/StatusLabel
@onready var call_delivery_button: Button = $HUD/TopPanel/MarginContainer/VBoxContainer/ShiftRow/ButtonRow/CallDeliveryButton
@onready var drop_box_button: Button = $HUD/TopPanel/MarginContainer/VBoxContainer/ShiftRow/ButtonRow/DropBoxButton
@onready var orders_bar: HBoxContainer = $HUD/OrdersBar

@onready var shop_overlay: ColorRect = $HUD/ShopOverlay
@onready var shop_title_label: Label = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/TitleLabel
@onready var shop_summary_label: Label = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/SummaryLabel
@onready var speed_info_label: Label = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/SpeedRow/SpeedInfo
@onready var speed_buy_button: Button = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/SpeedRow/SpeedBuyButton
@onready var strength_info_label: Label = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/StrengthRow/StrengthInfo
@onready var strength_buy_button: Button = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/StrengthRow/StrengthBuyButton
@onready var cart_info_label: Label = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/CartRow/CartInfo
@onready var cart_buy_button: Button = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/CartRow/CartBuyButton
@onready var next_shift_button: Button = $HUD/ShopOverlay/CenterContainer/ShopPanel/MarginContainer/VBoxContainer/NextShiftButton


func _ready() -> void:
	player.arrived_at_target.connect(_on_player_arrived)
	player.state_changed.connect(_refresh_ui)
	push_cart.contents_changed.connect(_refresh_ui)
	shelf.contents_changed.connect(_refresh_ui)

	order_manager.orders_changed.connect(_on_orders_changed)
	order_manager.order_completed.connect(_on_order_completed)
	order_manager.order_expired.connect(_on_order_expired)

	call_delivery_button.pressed.connect(_on_call_delivery_pressed)
	drop_box_button.pressed.connect(_on_drop_box_pressed)

	speed_buy_button.pressed.connect(_on_buy_speed)
	strength_buy_button.pressed.connect(_on_buy_strength)
	cart_buy_button.pressed.connect(_on_buy_cart)
	next_shift_button.pressed.connect(_on_next_shift_pressed)

	walk_marker.visible = false
	shop_overlay.visible = false

	_apply_all_upgrades()
	_start_shift(1)


func _process(delta: float) -> void:
	if outbound_flash_timer > 0.0:
		outbound_flash_timer = maxf(0.0, outbound_flash_timer - delta)
		var base_color := Color(0.18, 0.52, 0.34, 0.22)
		var flash_color := Color(0.32, 0.90, 0.52, 0.45)
		outbound_zone_rect.color = base_color.lerp(flash_color, outbound_flash_timer / 0.35)

	if not shift_active:
		return

	shift_time_left = maxf(0.0, shift_time_left - delta)
	if manual_delivery_cooldown > 0.0:
		manual_delivery_cooldown = maxf(0.0, manual_delivery_cooldown - delta)

	order_manager.tick(delta, shelf.get_stocked_skus())
	_update_order_card_timers()

	auto_delivery_timer -= delta
	var inbound_count: int = _count_inbound_boxes()
	if auto_delivery_timer <= 0.0 or (inbound_count <= 1 and auto_delivery_timer < 10.0):
		var spawned: int = _spawn_inbound_delivery(3, false)
		auto_delivery_timer = 14.0
		if spawned > 0:
			_set_status("Inbound truck arrived: +%d boxes unloaded onto pallet." % spawned)

	_refresh_shift_header()

	if shift_time_left <= 0.0:
		_end_shift()


func _unhandled_input(event: InputEvent) -> void:
	if not shift_active:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return

	var click_pos: Vector2 = get_global_mouse_position()
	get_viewport().set_input_as_handled()
	_handle_world_click(click_pos)


func _start_shift(num: int) -> void:
	shift_number = num
	shift_time_left = SHIFT_DURATION_BASE + float(num - 1) * 5.0
	shift_earnings = 0
	shift_orders_completed = 0
	shift_orders_missed = 0
	auto_delivery_timer = 14.0
	manual_delivery_cooldown = 0.0
	pending_action = Callable()
	shift_active = true
	shop_overlay.visible = false
	player.set_controls_enabled(true)

	order_manager.start_shift(shift_number, shelf.get_stocked_skus())
	var needed_to_fill: int = maxi(0, 5 - _count_inbound_boxes())
	if needed_to_fill > 0:
		_spawn_inbound_delivery(needed_to_fill, false)
	_try_auto_ship_staged_boxes()

	_refresh_box_visuals()
	_rebuild_order_cards()
	_set_status("Shift %d started! Ship matching colored boxes to the Outbound Dock." % shift_number)


func _end_shift() -> void:
	shift_active = false
	pending_action = Callable()
	walk_marker.visible = false
	order_manager.stop_shift()
	player.set_controls_enabled(false)
	_refresh_shop_ui()
	shop_overlay.visible = true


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
			_queue_or_execute(1090.0, _try_deliver_or_stage_outbound)
			return

		if player.contains_point(click_pos):
			_set_status("Place or drop your held box first before using the cart.")
			return

		_walk_to_floor(click_pos.x)
		return

	if player.is_pushing_cart():
		if player.contains_point(click_pos) or push_cart.contains_point(click_pos):
			_toggle_cart_use()
			return
		var blocked_box: WarehouseBox = _get_box_at_point(click_pos)
		if blocked_box != null:
			_set_status("Click your character to release the push cart before picking up a box.")
			return
		_walk_to_floor(click_pos.x)
		return

	var clicked_box: WarehouseBox = _get_box_at_point(click_pos)
	if clicked_box != null:
		_queue_or_execute(clicked_box.global_position.x, _try_pick_up_box.bind(clicked_box))
		return

	if player.contains_point(click_pos) or push_cart.contains_point(click_pos):
		_toggle_cart_use()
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
		var approach_dir: float = 1.0 if player.global_position.x >= target_x else -1.0
		var stand_x: float = target_x + approach_dir * 72.0
		player.move_to(stand_x)


func _on_player_arrived() -> void:
	walk_marker.visible = false
	if not shift_active:
		pending_action = Callable()
		return
	if pending_action.is_valid():
		var action: Callable = pending_action
		pending_action = Callable()
		action.call()


func _get_box_at_point(world_pos: Vector2) -> WarehouseBox:
	for i: int in range(boxes.size() - 1, -1, -1):
		var box: WarehouseBox = boxes[i]
		if not is_instance_valid(box) or box == player.held_box:
			continue
		if box.contains_point(world_pos):
			return box
	return null


func _is_point_in_outbound_zone(world_pos: Vector2) -> bool:
	return outbound_zone_rect.get_global_rect().has_point(world_pos)


func _try_pick_up_box(box: WarehouseBox) -> void:
	if not is_instance_valid(box):
		return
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
	_set_status("Holding %s (%s, %.0f kg). Deliver to Outbound Dock, load Cart, or organize on Shelf." % [
		box.box_id,
		WarehouseBox.get_sku_code(box.sku),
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
	_set_status("Loaded %s (%s) onto push cart. Click cart empty-handed to push." % [
		box.box_id,
		WarehouseBox.get_sku_code(box.sku),
	])


func _try_place_held_box_on_shelf(slot_index: int) -> void:
	if not player.is_holding_box():
		return
	if not shelf.is_slot_empty(slot_index):
		_set_status("That shelf slot is already occupied.")
		return
	var box: WarehouseBox = player.release_held_box()
	shelf.place_box(slot_index, box)
	_refresh_box_visuals()
	if not box.shelved_bonus_claimed:
		box.shelved_bonus_claimed = true
		cash += SHELVING_BONUS_CASH
		shift_earnings += SHELVING_BONUS_CASH
		score += SHELVING_BONUS_CASH * 10
		_set_status("Shelved %s (%s) on slot %d! +$%d organization bonus." % [
			box.box_id,
			WarehouseBox.get_sku_code(box.sku),
			slot_index + 1,
			SHELVING_BONUS_CASH,
		])
	else:
		_set_status("Placed %s (%s) on shelf slot %d." % [
			box.box_id,
			WarehouseBox.get_sku_code(box.sku),
			slot_index + 1,
		])


func _try_deliver_or_stage_outbound() -> void:
	if not player.is_holding_box():
		return
	var box: WarehouseBox = player.held_box
	var delivery: Dictionary = order_manager.try_deliver_box(box)
	if delivery.get("matched", false):
		player.release_held_box()
		_consume_shipped_box(box, delivery)
		return

	var free_index: int = outbound_boxes.find(null)
	if free_index == -1:
		_set_status("No active order needs %s right now, and Outbound staging is full." % WarehouseBox.get_sku_code(box.sku))
		return

	player.release_held_box()
	outbound_boxes[free_index] = box
	box.set_location(WarehouseBox.Location.OUTBOUND)
	box.outbound_slot_index = free_index
	box.global_position = OUTBOUND_SLOTS[free_index]
	_refresh_box_visuals()
	_set_status("No active order needs %s yet — staged at Outbound (auto-ships when ordered)." % WarehouseBox.get_sku_code(box.sku))


func _consume_shipped_box(box: WarehouseBox, delivery: Dictionary) -> void:
	var sku_code: String = WarehouseBox.get_sku_code(box.sku)
	var heavy_bonus: int = int(delivery.get("heavy_bonus", 0))
	if heavy_bonus > 0:
		cash += heavy_bonus
		shift_earnings += heavy_bonus
		score += heavy_bonus * 10

	boxes.erase(box)
	box.queue_free()
	outbound_flash_timer = 0.35
	_refresh_box_visuals()

	var order_id: int = int(delivery.get("order_id", 0))
	if delivery.get("completed", false):
		var payout: int = int(delivery.get("payout", 0))
		var speed_bonus: int = int(delivery.get("speed_bonus", 0))
		var extras: String = ""
		if speed_bonus > 0:
			extras += " +$%d fast!" % speed_bonus
		if heavy_bonus > 0:
			extras += " +$%d heavy★!" % heavy_bonus
		_set_status("Order #%d COMPLETE! Earned +$%d%s" % [order_id, payout, extras])
	else:
		var heavy_text: String = " (+$%d heavy★!)" % heavy_bonus if heavy_bonus > 0 else ""
		_set_status("Shipped %s toward Order #%d!%s" % [sku_code, order_id, heavy_text])


func _try_auto_ship_staged_boxes() -> void:
	if _is_checking_staged or not shift_active:
		return
	_is_checking_staged = true
	for i: int in range(outbound_boxes.size()):
		var staged: WarehouseBox = outbound_boxes[i]
		if staged == null or not is_instance_valid(staged):
			outbound_boxes[i] = null
			continue
		var delivery: Dictionary = order_manager.try_deliver_box(staged)
		if delivery.get("matched", false):
			outbound_boxes[i] = null
			_consume_shipped_box(staged, delivery)
	_is_checking_staged = false


func _remove_from_outbound(box: WarehouseBox) -> void:
	var idx: int = outbound_boxes.find(box)
	if idx != -1:
		outbound_boxes[idx] = null
	box.outbound_slot_index = -1


func _toggle_cart_use() -> void:
	if player.is_pushing_cart():
		pending_action = Callable()
		player.release_cart()
		_set_status("Released push cart. You can now pick up boxes manually.")
		return
	if player.is_holding_box():
		_set_status("Place or drop your held box before pushing the cart.")
		return
	_queue_or_execute(push_cart.global_position.x, _try_grab_cart)


func _try_grab_cart() -> void:
	if player.is_holding_box():
		_set_status("Place or drop your held box before pushing the cart.")
		return
	if player.is_pushing_cart():
		return
	player.attach_cart(push_cart)
	_set_status("Pushing cart (%.0f/%.0f kg). Click floor to move; click your character to release." % [
		push_cart.get_total_weight(),
		push_cart.max_weight,
	])


func _on_call_delivery_pressed() -> void:
	if not shift_active or manual_delivery_cooldown > 0.0:
		return
	var spawned: int = _spawn_inbound_delivery(3, true)
	if spawned > 0:
		manual_delivery_cooldown = DELIVERY_COOLDOWN_SECONDS
		auto_delivery_timer = 14.0
		_set_status("Delivery arrived: +%d boxes placed on the inbound pallet!" % spawned)
	else:
		_set_status("Inbound pallet is already full (6/6 boxes).")
	_refresh_ui()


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


func _on_orders_changed() -> void:
	_try_auto_ship_staged_boxes()
	_rebuild_order_cards()
	_refresh_ui()


func _on_order_completed(_order_id: int, payout: int, speed_bonus: int, score_gain: int) -> void:
	cash += payout + speed_bonus
	shift_earnings += payout + speed_bonus
	score += score_gain
	shift_orders_completed += 1
	total_orders_completed += 1
	_refresh_ui()


func _on_order_expired(order_id: int) -> void:
	shift_orders_missed += 1
	_set_status("Order #%d expired! Focus on low-timer tickets first." % order_id)


func _spawn_inbound_delivery(max_count: int, _announce: bool) -> int:
	var missing_skus: Array[WarehouseBox.SkuType] = _get_missing_order_skus()
	var spawned: int = 0
	for _i: int in range(max_count):
		var slot_pos: Vector2 = _find_next_free_inbound_slot()
		if slot_pos == Vector2.ZERO:
			break
		var chosen_sku: WarehouseBox.SkuType
		if missing_skus.size() > 0:
			chosen_sku = missing_skus.pop_front()
		else:
			chosen_sku = OrderManager.ALL_SKUS[randi() % OrderManager.ALL_SKUS.size()]

		var box: WarehouseBox = BOX_SCENE.instantiate() as WarehouseBox
		boxes_container.add_child(box)

		var sku_info: Dictionary = WarehouseBox.SKU_DATA[chosen_sku]
		var is_heavy: bool = strength_level >= 2 and randf() < 0.30
		var box_weight: float
		if is_heavy:
			var heavy_low: int = mini(23, int(round(player.max_carry_weight)))
			var heavy_high: int = int(round(player.max_carry_weight))
			box_weight = float(randi_range(heavy_low, heavy_high))
		else:
			var low_w: int = int(round(sku_info["min_w"]))
			var high_w: int = mini(int(round(sku_info["max_w"])), int(round(player.max_carry_weight)))
			box_weight = float(randi_range(low_w, maxi(low_w, high_w)))

		var id_str: String = "B%d" % next_box_seq
		next_box_seq += 1
		box.global_position = slot_pos
		box.configure(id_str, chosen_sku, box_weight, is_heavy)
		box.set_location(WarehouseBox.Location.INBOUND_PALLET)
		boxes.append(box)
		spawned += 1

	if spawned > 0:
		_refresh_box_visuals()
	return spawned


func _get_missing_order_skus() -> Array[WarehouseBox.SkuType]:
	var needed: Dictionary = order_manager.get_needed_sku_counts()
	var available: Dictionary = {}
	for box: WarehouseBox in boxes:
		if is_instance_valid(box):
			available[box.sku] = int(available.get(box.sku, 0)) + 1

	var missing: Array[WarehouseBox.SkuType] = []
	for sku_key: WarehouseBox.SkuType in needed.keys():
		var diff: int = int(needed[sku_key]) - int(available.get(sku_key, 0))
		for _k: int in range(maxi(diff, 0)):
			missing.append(sku_key)
	missing.shuffle()
	return missing


func _count_inbound_boxes() -> int:
	var count: int = 0
	for box: WarehouseBox in boxes:
		if is_instance_valid(box) and box.location == WarehouseBox.Location.INBOUND_PALLET:
			count += 1
	return count


func _find_next_free_inbound_slot() -> Vector2:
	var best_col: int = -1
	var best_row: int = 99
	for col_idx: int in range(INBOUND_COLUMNS.size()):
		var col_x: float = INBOUND_COLUMNS[col_idx]
		var free_row: int = -1
		for row_idx: int in range(INBOUND_ROW_YS.size()):
			var row_y: float = INBOUND_ROW_YS[row_idx]
			if not _is_inbound_spot_occupied(col_x, row_y):
				free_row = row_idx
				break
		if free_row != -1 and free_row < best_row:
			best_row = free_row
			best_col = col_idx
	if best_col == -1:
		return Vector2.ZERO
	return Vector2(INBOUND_COLUMNS[best_col], INBOUND_ROW_YS[best_row])


func _is_inbound_spot_occupied(col_x: float, row_y: float) -> bool:
	for box: WarehouseBox in boxes:
		if not is_instance_valid(box) or box.location != WarehouseBox.Location.INBOUND_PALLET:
			continue
		if absf(box.global_position.x - col_x) < 20.0 and absf(box.global_position.y - row_y) < 20.0:
			return true
	return false


func _rebuild_order_cards() -> void:
	for child: Node in orders_bar.get_children():
		child.queue_free()
	order_card_widgets.clear()

	if order_manager.active_orders.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Waiting for next shipping order..."
		empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		orders_bar.add_child(empty_lbl)
		return

	for order: Dictionary in order_manager.active_orders:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(300.0, 78.0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(margin)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 5)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(vbox)

		var header := HBoxContainer.new()
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(header)

		var title_lbl := Label.new()
		title_lbl.text = "Order #%d" % int(order["id"])
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(title_lbl)

		var pay_lbl := Label.new()
		pay_lbl.text = "+$%d  " % int(order["payout"])
		pay_lbl.add_theme_color_override("font_color", Color(0.50, 0.94, 0.62, 1.0))
		pay_lbl.add_theme_font_size_override("font_size", 14)
		pay_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(pay_lbl)

		var time_lbl := Label.new()
		time_lbl.text = "%ds" % int(ceil(float(order["time_left"])))
		time_lbl.add_theme_font_size_override("font_size", 14)
		time_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(time_lbl)

		var items_row := HBoxContainer.new()
		items_row.add_theme_constant_override("separation", 12)
		items_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(items_row)

		var items_dict: Dictionary = order["items"]
		for sku_key: WarehouseBox.SkuType in items_dict.keys():
			var item_group := HBoxContainer.new()
			item_group.add_theme_constant_override("separation", 5)
			item_group.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var swatch := ColorRect.new()
			swatch.custom_minimum_size = Vector2(14.0, 14.0)
			swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			swatch.color = WarehouseBox.get_sku_color(sku_key)
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			item_group.add_child(swatch)

			var entry: Dictionary = items_dict[sku_key]
			var delivered: int = int(entry["delivered"])
			var needed: int = int(entry["needed"])
			var item_lbl := Label.new()
			item_lbl.text = "%s %d/%d" % [WarehouseBox.get_sku_code(sku_key), delivered, needed]
			item_lbl.add_theme_font_size_override("font_size", 13)
			if delivered >= needed:
				item_lbl.add_theme_color_override("font_color", Color(0.52, 0.88, 0.58, 0.85))
			item_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			item_group.add_child(item_lbl)

			items_row.add_child(item_group)

		var progress := ProgressBar.new()
		progress.custom_minimum_size = Vector2(0.0, 6.0)
		progress.show_percentage = false
		progress.min_value = 0.0
		progress.max_value = float(order["max_time"])
		progress.value = float(order["time_left"])
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(progress)

		orders_bar.add_child(card)
		order_card_widgets.append({
			"order_id": int(order["id"]),
			"time_label": time_lbl,
			"bar": progress,
		})

	_update_order_card_timers()


func _update_order_card_timers() -> void:
	for widget: Dictionary in order_card_widgets:
		var oid: int = int(widget["order_id"])
		var matched_order: Dictionary = {}
		for order: Dictionary in order_manager.active_orders:
			if int(order["id"]) == oid:
				matched_order = order
				break
		if matched_order.is_empty():
			continue
		var time_left: float = float(matched_order["time_left"])
		var time_lbl: Label = widget["time_label"] as Label
		var bar: ProgressBar = widget["bar"] as ProgressBar
		if is_instance_valid(time_lbl):
			time_lbl.text = "%ds" % int(ceil(time_left))
			if time_left <= 8.0:
				time_lbl.add_theme_color_override("font_color", Color(0.98, 0.35, 0.35, 1.0))
			elif time_left <= 16.0:
				time_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.32, 1.0))
			else:
				time_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96, 1.0))
		if is_instance_valid(bar):
			bar.value = time_left


func _apply_all_upgrades() -> void:
	player.apply_upgrades(speed_level, strength_level)
	push_cart.apply_upgrade(cart_level)


func _on_buy_speed() -> void:
	if speed_level >= MAX_UPGRADE_LEVEL:
		return
	var cost: int = SPEED_COSTS[speed_level]
	if cash < cost:
		return
	cash -= cost
	speed_level += 1
	_apply_all_upgrades()
	_refresh_shop_ui()
	_refresh_ui()


func _on_buy_strength() -> void:
	if strength_level >= MAX_UPGRADE_LEVEL:
		return
	var cost: int = STRENGTH_COSTS[strength_level]
	if cash < cost:
		return
	cash -= cost
	strength_level += 1
	_apply_all_upgrades()
	_refresh_shop_ui()
	_refresh_ui()


func _on_buy_cart() -> void:
	if cart_level >= MAX_UPGRADE_LEVEL:
		return
	var cost: int = CART_COSTS[cart_level]
	if cash < cost:
		return
	cash -= cost
	cart_level += 1
	_apply_all_upgrades()
	_refresh_shop_ui()
	_refresh_ui()


func _on_next_shift_pressed() -> void:
	_start_shift(shift_number + 1)


func _refresh_shop_ui() -> void:
	shop_title_label.text = "SHIFT %d COMPLETE!" % shift_number
	shop_summary_label.text = "Orders Completed: %d   |   Missed: %d   |   Shift Earnings: +$%d\nAvailable Cash: $%d   |   Total Score: %d" % [
		shift_orders_completed,
		shift_orders_missed,
		shift_earnings,
		cash,
		score,
	]

	if speed_level >= MAX_UPGRADE_LEVEL:
		speed_info_label.text = "Work Boots (Lv.%d MAX) — Walk Speed: %.0f px/s" % [speed_level, player.base_move_speed]
		speed_buy_button.text = "MAXED"
		speed_buy_button.disabled = true
	else:
		var cost: int = SPEED_COSTS[speed_level]
		speed_info_label.text = "Work Boots (Lv.%d -> %d) — +40 px/s Walk Speed" % [speed_level, speed_level + 1]
		speed_buy_button.text = "Buy $%d" % cost
		speed_buy_button.disabled = cash < cost

	if strength_level >= MAX_UPGRADE_LEVEL:
		strength_info_label.text = "Lifting Belt (Lv.%d MAX) — Carry Cap: %.0f kg (+Heavy★ Crates)" % [strength_level, player.max_carry_weight]
		strength_buy_button.text = "MAXED"
		strength_buy_button.disabled = true
	else:
		var cost: int = STRENGTH_COSTS[strength_level]
		strength_info_label.text = "Lifting Belt (Lv.%d -> %d) — +8 kg Carry Cap & Heavy★ Bonus Crates" % [strength_level, strength_level + 1]
		strength_buy_button.text = "Buy $%d" % cost
		strength_buy_button.disabled = cash < cost

	if cart_level >= MAX_UPGRADE_LEVEL:
		cart_info_label.text = "Heavy-Duty Cart (Lv.%d MAX) — %.0f kg / %d Box Slots" % [cart_level, push_cart.max_weight, push_cart.max_boxes]
		cart_buy_button.text = "MAXED"
		cart_buy_button.disabled = true
	else:
		var cost: int = CART_COSTS[cart_level]
		cart_info_label.text = "Heavy-Duty Cart (Lv.%d -> %d) — +15 kg & +1 Box Slot" % [cart_level, cart_level + 1]
		cart_buy_button.text = "Buy $%d" % cost
		cart_buy_button.disabled = cash < cost

	next_shift_button.text = "Start Shift %d" % (shift_number + 1)


func _refresh_box_visuals() -> void:
	for box: WarehouseBox in boxes:
		if not is_instance_valid(box):
			continue
		var blocked: bool = box.location == WarehouseBox.Location.INBOUND_PALLET and box.has_box_above(boxes)
		box.update_visuals(blocked)


func _set_status(message: String) -> void:
	status_message = message
	_refresh_ui()


func _refresh_shift_header() -> void:
	if shift_label != null:
		var mins: int = int(shift_time_left) / 60
		var secs: int = int(shift_time_left) % 60
		shift_label.text = "Shift %d  |  Time: %02d:%02d  |  Cash: $%d  |  Score: %d  |  Orders: %d" % [
			shift_number,
			mins,
			secs,
			cash,
			score,
			total_orders_completed,
		]
	if call_delivery_button != null:
		if manual_delivery_cooldown > 0.0:
			call_delivery_button.text = "Delivery (%ds)" % int(ceil(manual_delivery_cooldown))
			call_delivery_button.disabled = true
		else:
			call_delivery_button.text = "Call Delivery"
			call_delivery_button.disabled = not shift_active or _count_inbound_boxes() >= 6


func _refresh_ui() -> void:
	_refresh_shift_header()
	if stats_label != null:
		var held_text: String = "None (0/%.0f kg)" % player.max_carry_weight
		if player.is_holding_box():
			held_text = "%s %s (%.0f/%.0f kg)" % [
				player.held_box.box_id,
				WarehouseBox.get_sku_code(player.held_box.sku),
				player.get_held_weight(),
				player.max_carry_weight,
			]
		var cart_state: String = "Pushing" if player.is_pushing_cart() else "Released"
		stats_label.text = "Held: %s  |  Cart: %.0f/%.0f kg (%d/%d, %s)  |  Speed: %.0f px/s" % [
			held_text,
			push_cart.get_total_weight(),
			push_cart.max_weight,
			push_cart.boxes.size(),
			push_cart.max_boxes,
			cart_state,
			player.get_current_move_speed(),
		]
	if status_label != null:
		status_label.text = status_message
	if drop_box_button != null:
		drop_box_button.disabled = not shift_active or not player.is_holding_box()

class_name OrderManager
extends Node

signal orders_changed
signal order_completed(order_id: int, payout: int, speed_bonus: int, score_gain: int)
signal order_expired(order_id: int)

const MAX_ACTIVE_ORDERS: int = 3
const ALL_SKUS: Array[WarehouseBox.SkuType] = [
	WarehouseBox.SkuType.RED,
	WarehouseBox.SkuType.BLUE,
	WarehouseBox.SkuType.GREEN,
	WarehouseBox.SkuType.GOLD,
]

var active_orders: Array[Dictionary] = []
var next_order_id: int = 1
var current_shift: int = 1
var spawn_cooldown: float = 0.0
var active: bool = false


func start_shift(shift_num: int, preferred_skus: Array[WarehouseBox.SkuType] = []) -> void:
	current_shift = shift_num
	active_orders.clear()
	spawn_cooldown = 0.0
	active = true
	for _i: int in range(MAX_ACTIVE_ORDERS):
		_spawn_order(preferred_skus)
	orders_changed.emit()


func stop_shift() -> void:
	active = false


func tick(delta: float, preferred_skus: Array[WarehouseBox.SkuType] = []) -> void:
	if not active:
		return

	var changed: bool = false
	for i: int in range(active_orders.size() - 1, -1, -1):
		var order: Dictionary = active_orders[i]
		order["time_left"] = maxf(0.0, float(order["time_left"]) - delta)
		if float(order["time_left"]) <= 0.0:
			var expired_id: int = int(order["id"])
			active_orders.remove_at(i)
			order_expired.emit(expired_id)
			changed = true

	if active_orders.size() < MAX_ACTIVE_ORDERS:
		spawn_cooldown -= delta
		if spawn_cooldown <= 0.0:
			_spawn_order(preferred_skus)
			spawn_cooldown = 2.0
			changed = true

	if changed:
		orders_changed.emit()


func try_deliver_box(box: WarehouseBox) -> Dictionary:
	var best_idx: int = -1
	var best_time: float = INF
	for i: int in range(active_orders.size()):
		var order: Dictionary = active_orders[i]
		var items: Dictionary = order["items"]
		if items.has(box.sku):
			var entry: Dictionary = items[box.sku]
			if int(entry["delivered"]) < int(entry["needed"]):
				if float(order["time_left"]) < best_time:
					best_time = float(order["time_left"])
					best_idx = i

	if best_idx == -1:
		return {"matched": false}

	var matched_order: Dictionary = active_orders[best_idx]
	var order_id: int = int(matched_order["id"])
	var items_dict: Dictionary = matched_order["items"]
	items_dict[box.sku]["delivered"] = int(items_dict[box.sku]["delivered"]) + 1

	var heavy_bonus: int = 15 if box.is_heavy_bonus else 0
	var completed: bool = _is_order_complete(matched_order)
	var payout: int = 0
	var speed_bonus: int = 0
	var score_gain: int = 0

	if completed:
		payout = int(matched_order["payout"])
		var ratio: float = float(matched_order["time_left"]) / maxf(float(matched_order["max_time"]), 1.0)
		if ratio >= 0.45:
			speed_bonus = int(round(float(payout) * 0.25))
		score_gain = (payout + speed_bonus) * 10
		active_orders.remove_at(best_idx)
		spawn_cooldown = minf(spawn_cooldown, 1.5)
		order_completed.emit(order_id, payout, speed_bonus, score_gain)

	orders_changed.emit()
	return {
		"matched": true,
		"order_id": order_id,
		"completed": completed,
		"payout": payout,
		"speed_bonus": speed_bonus,
		"heavy_bonus": heavy_bonus,
		"score_gain": score_gain,
	}


func get_needed_sku_counts() -> Dictionary:
	var counts: Dictionary = {}
	for order: Dictionary in active_orders:
		var items: Dictionary = order["items"]
		for sku_key: WarehouseBox.SkuType in items.keys():
			var rem: int = int(items[sku_key]["needed"]) - int(items[sku_key]["delivered"])
			if rem > 0:
				counts[sku_key] = int(counts.get(sku_key, 0)) + rem
	return counts


func _is_order_complete(order: Dictionary) -> bool:
	var items: Dictionary = order["items"]
	for sku_key: WarehouseBox.SkuType in items.keys():
		if int(items[sku_key]["delivered"]) < int(items[sku_key]["needed"]):
			return false
	return true


func _spawn_order(preferred_skus: Array[WarehouseBox.SkuType]) -> void:
	var max_items: int = 2 if current_shift == 1 else mini(3, 1 + current_shift)
	var item_count: int = randi_range(1, max_items)
	var items: Dictionary = {}

	for i: int in range(item_count):
		var chosen_sku: WarehouseBox.SkuType
		if i == 0 and preferred_skus.size() > 0 and randf() < 0.55:
			chosen_sku = preferred_skus[randi() % preferred_skus.size()]
		else:
			chosen_sku = ALL_SKUS[randi() % ALL_SKUS.size()]

		if not items.has(chosen_sku):
			items[chosen_sku] = {"needed": 1, "delivered": 0}
		else:
			items[chosen_sku]["needed"] = int(items[chosen_sku]["needed"]) + 1

	var base_time: float = maxf(34.0, 52.0 - float(current_shift - 1) * 3.0) + float(item_count - 1) * 14.0
	var payout: int = 25 * item_count + (item_count - 1) * 10 + (current_shift - 1) * 5

	var order: Dictionary = {
		"id": next_order_id,
		"items": items,
		"payout": payout,
		"time_left": base_time,
		"max_time": base_time,
	}
	next_order_id += 1
	active_orders.append(order)

class_name InventoryData
extends RefCounted
## Pure slot-based inventory container supporting size-tiered stacking (25/15/5),
## stack splitting, merging/swapping, overflow reporting, and safe serialization.

var max_slots: int = 30
var slots: Array[ItemInstance] = []


func _init(p_max_slots: int = 30) -> void:
	max_slots = maxi(0, p_max_slots)
	slots.resize(max_slots)


## Adds `item` by stacking onto compatible slots first, then filling empty slots.
## Returns leftover quantity (0 if all fit) and updates `item.quantity` to leftover.
func add_item(item: ItemInstance) -> int:
	if item == null:
		return 0
	if item.quantity <= 0 or item.template_id.is_empty():
		return maxi(0, item.quantity)

	var max_stack: int = item.get_max_stack()

	# Pass 1: Stack onto compatible existing slots.
	if max_stack > 1:
		for i: int in range(slots.size()):
			var existing: ItemInstance = slots[i]
			if existing == null or not existing.can_stack_with(item):
				continue
			var existing_limit: int = existing.get_max_stack()
			if existing.quantity >= existing_limit:
				continue
			var transfer: int = mini(existing_limit - existing.quantity, item.quantity)
			existing.quantity += transfer
			item.quantity -= transfer
			if item.quantity <= 0:
				item.quantity = 0
				return 0

	# Pass 2: Place remaining units across empty slots up to max_stack.
	for i: int in range(slots.size()):
		if slots[i] != null:
			continue
		var place_amount: int = mini(max_stack, item.quantity)
		slots[i] = item.duplicate_instance(place_amount)
		item.quantity -= place_amount
		if item.quantity <= 0:
			item.quantity = 0
			return 0

	return item.quantity


## Removes up to `amount` units from `slot_index` and returns the removed ItemInstance.
func remove_at(slot_index: int, amount: int = 1) -> ItemInstance:
	if not _is_valid_index(slot_index) or amount <= 0:
		return null
	var existing: ItemInstance = slots[slot_index]
	if existing == null:
		return null
	if amount >= existing.quantity:
		slots[slot_index] = null
		return existing
	return existing.split_stack(amount)


## Splits `amount` units from `from_slot` into `to_slot` (or first empty slot if -1).
func split_slot(from_slot: int, amount: int, to_slot: int = -1) -> bool:
	if not _is_valid_index(from_slot):
		return false
	var source: ItemInstance = slots[from_slot]
	if source == null or amount <= 0 or amount >= source.quantity:
		return false

	var target_index: int = to_slot
	if target_index == -1:
		target_index = find_first_empty_slot()
		if target_index == -1:
			return false
	else:
		if not _is_valid_index(target_index) or target_index == from_slot:
			return false

	var target: ItemInstance = slots[target_index]
	if target == null:
		var split_item: ItemInstance = source.split_stack(amount)
		if split_item == null:
			return false
		slots[target_index] = split_item
		return true

	if source.can_stack_with(target) and target.quantity + amount <= target.get_max_stack():
		var moved: ItemInstance = source.split_stack(amount)
		if moved == null:
			return false
		target.quantity += moved.quantity
		return true

	return false


## Merges `from_slot` onto `to_slot` if compatible with space, otherwise swaps slots.
func merge_or_swap(from_slot: int, to_slot: int) -> bool:
	if not _is_valid_index(from_slot) or not _is_valid_index(to_slot):
		return false
	if from_slot == to_slot:
		return false

	var source: ItemInstance = slots[from_slot]
	if source == null:
		return false

	var target: ItemInstance = slots[to_slot]
	if target == null:
		slots[to_slot] = source
		slots[from_slot] = null
		return true

	if target.can_stack_with(source):
		var target_limit: int = target.get_max_stack()
		if target.quantity < target_limit:
			var transfer: int = mini(target_limit - target.quantity, source.quantity)
			target.quantity += transfer
			source.quantity -= transfer
			if source.quantity <= 0:
				slots[from_slot] = null
			return true

	slots[to_slot] = source
	slots[from_slot] = target
	return true


## Returns the number of empty slots in the inventory.
func get_free_slot_count() -> int:
	var free_count: int = 0
	for item: ItemInstance in slots:
		if item == null:
			free_count += 1
	return free_count


## Returns the index of the first empty slot, or -1 when full.
func find_first_empty_slot() -> int:
	for i: int in range(slots.size()):
		if slots[i] == null:
			return i
	return -1


## Returns the ItemInstance at `slot_index`, or null if out of bounds or empty.
func get_item(slot_index: int) -> ItemInstance:
	if not _is_valid_index(slot_index):
		return null
	return slots[slot_index]


## Simulates whether all `items` can fit into the inventory without mutating state.
func can_fit_items(items: Array[ItemInstance], extra_free_slots: int = 0) -> bool:
	var available_empty: int = get_free_slot_count() + maxi(0, extra_free_slots)
	var sim_stacks: Array[Dictionary] = []

	for existing: ItemInstance in slots:
		if existing == null:
			continue
		var limit: int = existing.get_max_stack()
		if limit > 1 and existing.quantity < limit:
			sim_stacks.append({
				"item": existing,
				"qty": existing.quantity,
				"max_stack": limit,
			})

	for incoming: ItemInstance in items:
		if incoming == null or incoming.quantity <= 0:
			continue
		if incoming.template_id.is_empty():
			return false

		var remaining: int = incoming.quantity
		var incoming_limit: int = incoming.get_max_stack()

		if incoming_limit > 1:
			for entry: Dictionary in sim_stacks:
				var stack_item: ItemInstance = entry["item"] as ItemInstance
				if not stack_item.can_stack_with(incoming):
					continue
				var entry_limit: int = entry["max_stack"] as int
				var entry_qty: int = entry["qty"] as int
				if entry_qty >= entry_limit:
					continue
				var transfer: int = mini(entry_limit - entry_qty, remaining)
				entry["qty"] = entry_qty + transfer
				remaining -= transfer
				if remaining <= 0:
					break

		while remaining > 0:
			if available_empty <= 0:
				return false
			available_empty -= 1
			var put: int = mini(incoming_limit, remaining)
			remaining -= put
			if put < incoming_limit and incoming_limit > 1:
				sim_stacks.append({
					"item": incoming,
					"qty": put,
					"max_stack": incoming_limit,
				})

	return true


## Serializes slot layout and capacity into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	var serialized_slots: Array[Variant] = []
	serialized_slots.resize(slots.size())
	for i: int in range(slots.size()):
		var item: ItemInstance = slots[i]
		serialized_slots[i] = item.to_dict() if item != null else null
	return {
		"max_slots": max_slots,
		"slots": serialized_slots,
	}


## Reconstructs an InventoryData from serialized data, validating capacity and items.
static func from_dict(data: Dictionary, template_resolver: Callable = Callable()) -> InventoryData:
	var cap: int = 30
	if data.has("max_slots"):
		var raw_cap: Variant = data.get("max_slots")
		if raw_cap is int or raw_cap is float:
			var parsed_cap: int = int(raw_cap)
			if parsed_cap >= 0:
				cap = parsed_cap

	var inv := InventoryData.new(cap)
	var raw_slots: Variant = data.get("slots", [])
	if raw_slots is Array:
		var arr: Array = raw_slots as Array
		var limit: int = mini(arr.size(), cap)
		for i: int in range(limit):
			var entry: Variant = arr[i]
			if entry is Dictionary:
				inv.slots[i] = ItemInstance.from_dict(entry as Dictionary, template_resolver)

	return inv


func _is_valid_index(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < slots.size()

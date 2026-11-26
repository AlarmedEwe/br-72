class_name HybridInventory
extends Node
## Hybrid player inventory for 72 Horas (BR 72).
##
## Combines:
## - 4 quick-access pocket slots (`MAX_POCKET_SLOTS = 4`) for light items (`not item.is_heavy`).
## - 1 active two-handed slot (`hands_item` OR `hands_container`, mutually exclusive)
##   for bulky/heavy items (`is_heavy == true`), preventing carrying a second heavy object
##   until the current one is dropped or stored.

signal inventory_changed()
signal hands_changed(hands_item: ItemData, hands_container: ContainerData)

const MAX_POCKET_SLOTS: int = 4

var pocket_items: Array[ItemData] = []
var hands_item: ItemData = null
var hands_container: ContainerData = null


func _ready() -> void:
	if GameManager != null and not GameManager.session_reset.is_connected(reset_inventory):
		GameManager.session_reset.connect(reset_inventory)


## Adds a light (`not item.is_heavy`) item to the pocket slots if space is available.
func add_to_pocket(item: ItemData) -> bool:
	if item == null or item.is_heavy:
		return false
	if pocket_items.size() >= MAX_POCKET_SLOTS:
		return false

	pocket_items.append(item)
	inventory_changed.emit()
	return true


## Removes a specific item instance from the pocket slots.
func remove_from_pocket(item: ItemData) -> bool:
	if item == null:
		return false
	var index: int = pocket_items.find(item)
	if index == -1:
		return false

	pocket_items.remove_at(index)
	inventory_changed.emit()
	return true


## Removes and returns the pocket item at `slot_index`, or `null` if out of bounds.
func remove_from_pocket_at(slot_index: int) -> ItemData:
	if slot_index < 0 or slot_index >= pocket_items.size():
		return null

	var removed: ItemData = pocket_items[slot_index]
	pocket_items.remove_at(slot_index)
	inventory_changed.emit()
	return removed


## Returns the pocket item at `slot_index`, or `null` if empty/out of bounds.
func get_pocket_item(slot_index: int) -> ItemData:
	if slot_index < 0 or slot_index >= pocket_items.size():
		return null
	return pocket_items[slot_index]


## Returns true if all 4 pocket slots are currently occupied.
func is_pocket_full() -> bool:
	return pocket_items.size() >= MAX_POCKET_SLOTS


## Returns the number of free pocket slots remaining.
func get_free_pocket_slots() -> int:
	return maxi(0, MAX_POCKET_SLOTS - pocket_items.size())


## Returns true if the player has an item matching `special_tag` in pockets or in hands.
## Also matches canonical container tags (`CONTAINER_BUCKET`, `CONTAINER_GALLON_20L`) when
## holding the corresponding `ContainerData`.
func has_item_with_tag(tag: String) -> bool:
	if tag.is_empty():
		return false

	for item in pocket_items:
		if item != null and item.special_tag == tag:
			return true

	if hands_item != null and hands_item.special_tag == tag:
		return true

	if hands_container != null:
		if tag == "CONTAINER_BUCKET" and hands_container.container_id == "bucket_15l":
			return true
		if tag == "CONTAINER_GALLON_20L" and hands_container.container_id == "gallon_20l":
			return true

	return false


## Finds and returns the first `ItemData` matching `special_tag` without removing it.
func find_item_with_tag(tag: String) -> ItemData:
	if tag.is_empty():
		return null

	for item in pocket_items:
		if item != null and item.special_tag == tag:
			return item

	if hands_item != null and hands_item.special_tag == tag:
		return hands_item

	return null


## Consumes (removes) and returns the first `ItemData` matching `special_tag` from pockets
## or from `hands_item`. Returns `null` if no matching item is found.
func consume_item_with_tag(tag: String) -> ItemData:
	if tag.is_empty():
		return null

	for i in range(pocket_items.size()):
		var item: ItemData = pocket_items[i]
		if item != null and item.special_tag == tag:
			pocket_items.remove_at(i)
			inventory_changed.emit()
			return item

	if hands_item != null and hands_item.special_tag == tag:
		var consumed: ItemData = hands_item
		hands_item = null
		hands_changed.emit(hands_item, hands_container)
		inventory_changed.emit()
		return consumed

	return null


## Equips a bulky/heavy `ItemData` in the active two-handed slot.
## Fails if the player's hands are already holding an item or container.
func equip_in_hands(item: ItemData) -> bool:
	if item == null:
		return false
	if is_hands_occupied():
		return false

	hands_container = null
	hands_item = item
	hands_changed.emit(hands_item, hands_container)
	inventory_changed.emit()
	return true


## Equips a `ContainerData` (bucket, 20L gallon) in the active two-handed slot.
## Fails if the player's hands are already holding an item or container.
func equip_container_in_hands(container: ContainerData) -> bool:
	if container == null:
		return false
	if is_hands_occupied():
		return false

	hands_item = null
	hands_container = container
	hands_changed.emit(hands_item, hands_container)
	inventory_changed.emit()
	return true


## Clears the active hands slot and returns the previously held `ItemData` or `ContainerData`
## (or `null` if hands were already empty).
func clear_hands() -> Resource:
	if not is_hands_occupied():
		return null

	var released: Resource = hands_item if hands_item != null else hands_container
	hands_item = null
	hands_container = null
	hands_changed.emit(hands_item, hands_container)
	inventory_changed.emit()
	return released


## Convenience helper that routes light items to pockets and heavy items to hands.
func try_add_item(item: ItemData) -> bool:
	if item == null:
		return false
	if item.is_heavy:
		return equip_in_hands(item)
	return add_to_pocket(item)


## Returns true if the player is currently holding any item or container in hands.
func is_hands_occupied() -> bool:
	return hands_item != null or hands_container != null


## Returns true if the player is currently carrying a heavy/bulky object in hands
## (triggers the -25% movement speed penalty in `SurvivalVitals`).
func is_carrying_heavy() -> bool:
	if hands_item != null and hands_item.is_heavy:
		return true
	if hands_container != null and hands_container.is_heavy:
		return true
	return false


## Resets pockets and hands back to an empty state.
func reset_inventory() -> void:
	pocket_items.clear()
	hands_item = null
	hands_container = null
	hands_changed.emit(hands_item, hands_container)
	inventory_changed.emit()

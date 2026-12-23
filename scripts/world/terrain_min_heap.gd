extends RefCounted  # Reference-counted priority queue used by depression filling.
class_name TerrainMinHeap  # Global class name for the float-keyed minimum heap.

var _keys: PackedFloat32Array = PackedFloat32Array()  # Parallel packed storage of priority keys.
var _values: PackedInt32Array = PackedInt32Array()  # Parallel packed storage of integer cell identifiers.
var popped_key: float = 0.0  # Priority of the most recently removed element.


# Reports how many cells currently wait in the heap.
func size() -> int:  # Used by callers that need to drain the queue safely.
	return _values.size()  # The two parallel buffers always have equal length.


# Removes every stored element without reallocating the heap object.
func clear() -> void:  # Reset the queue between hydrology runs.
	_keys.clear()  # Release stored priority keys.
	_values.clear()  # Release stored cell identifiers.
	popped_key = 0.0  # Reset the diagnostic key property.


# Inserts a priority key and its cell identifier while preserving the heap invariant.
func push(key: float, value: int) -> void:  # Add one coarse-grid cell to the frontier.
	var child_index: int = _values.size()  # New element starts at the end of the complete tree.
	_keys.append(key)  # Extend the key buffer by one slot.
	_values.append(value)  # Extend the value buffer by one slot.
	while child_index > 0:  # Bubble upward until the parent has a smaller or equal key.
		var parent_index: int = (child_index - 1) >> 1  # Integer parent index in a binary heap.
		if _keys[parent_index] <= key:  # Stop when the heap ordering already holds.
			break  # The element has found its final position.
		_keys[child_index] = _keys[parent_index]  # Pull the larger parent key downward.
		_values[child_index] = _values[parent_index]  # Move the parent identifier with its key.
		child_index = parent_index  # Continue the climb from the former parent position.
	_keys[child_index] = key  # Store the new key in its resting slot.
	_values[child_index] = value  # Store the new identifier beside its key.


# Removes the smallest element, records its key for the caller, and returns its identifier.
func pop() -> int:  # Extract the lowest-frontier cell in logarithmic time.
	var root_value: int = _values[0]  # Remember the identifier being returned.
	popped_key = _keys[0]  # Expose the matching priority to the caller without allocating a tuple.
	var last_index: int = _values.size() - 1  # Index of the final element in the complete tree.
	if last_index < 1:  # Handle an empty or single-element heap.
		_keys.resize(0)  # Clear the single key or already empty key buffer.
		_values.resize(0)  # Clear the single identifier or already empty value buffer.
		return root_value  # The former root was the only element.
	var moved_key: float = _keys[last_index]  # Save the last leaf priority before shrinking.
	var moved_value: int = _values[last_index]  # Save the last leaf identifier before shrinking.
	_keys.resize(last_index)  # Remove the duplicated final slot from the key buffer.
	_values.resize(last_index)  # Remove the duplicated final slot from the identifier buffer.
	var parent_index: int = 0  # Sift the moved leaf downward from the root.
	var heap_size: int = last_index  # Remaining elements after extraction.
	while parent_index * 2 + 1 < heap_size:  # Continue while a left child exists.
		var left_index: int = parent_index * 2 + 1  # Left child index.
		var right_index: int = left_index + 1  # Right child index.
		var smaller_index: int = left_index  # Start by assuming the left child is smaller.
		if right_index < heap_size and _keys[right_index] < _keys[left_index]:  # Compare both children when the right one exists.
			smaller_index = right_index  # Choose the right child when it has the smaller key.
		if moved_key <= _keys[smaller_index]:  # Stop when the moved element is already ordered.
			break  # The destination slot has been found.
		_keys[parent_index] = _keys[smaller_index]  # Lift the smaller child key upward.
		_values[parent_index] = _values[smaller_index]  # Lift the child identifier with its key.
		parent_index = smaller_index  # Continue sifting from the child position.
	_keys[parent_index] = moved_key  # Place the moved key into its final slot.
	_values[parent_index] = moved_value  # Place the moved identifier beside it.
	return root_value  # Return the identifier of the extracted minimum.

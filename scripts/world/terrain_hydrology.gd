extends RefCounted  # Reference-counted downhill drainage solver for the terrain.
class_name TerrainHydrology  # Global class name for river network generation.

# The drainage grid is fine enough for winding river paths yet fast enough for pure GDScript generation.
const COARSE_RESOLUTION: int = 512  # Number of drainage cells along one side of the square grid.
const COARSE_SHIFT: int = 9  # Power-of-two grid side expressed as a bit shift for fast cell indexing.
const COARSE_MASK: int = 511  # Bit mask that extracts a column from a coarse cell index.
const RIVER_ACCUMULATION_THRESHOLD: float = 260.0  # Upstream cell count needed before a drainage path becomes a river.
const RIVER_WIDTH_BASE: float = 0.18  # Minimum river width in coarse-cell units so headwaters begin thin.
const RIVER_WIDTH_GAIN: float = 0.030  # Width growth per square root of upstream accumulation.
const RIVER_MAX_RADIUS_TEXELS: float = 12.0  # Upper bound that keeps broad rivers from swallowing land.
const RIVER_BANK_EXTENSION_TEXELS: float = 3.5  # Width of the damp riparian bank blending outside the water edge.
const RIVER_BANK_STRENGTH: float = 0.72  # Peak strength of the riparian corridor mask outside the channel.
const RIVER_SMOOTHING_PASSES: int = 2  # Chaikin corner-cutting passes turn coarse directions into flowing curves.
const MAX_CHAIN_STEPS: int = 100000  # Safety bound that prevents unexpected cycles from hanging generation.
const NEIGHBOR_OFFSETS: Array[Vector2i] = [  # The eight neighbor directions used for drainage routing.
	Vector2i(-1, -1),  # West and north diagonal.
	Vector2i(0, -1),  # Directly north.
	Vector2i(1, -1),  # East and north diagonal.
	Vector2i(-1, 0),  # Directly west.
	Vector2i(1, 0),  # Directly east.
	Vector2i(-1, 1),  # West and south diagonal.
	Vector2i(0, 1),  # Directly south.
	Vector2i(1, 1),  # East and south diagonal.
]  # End of the neighbor table.

var river_mask: PackedByteArray = PackedByteArray()  # Antialiased river coverage at the full terrain texture resolution.
var bank_mask: PackedByteArray = PackedByteArray()  # Antialiased damp riparian corridor surrounding every river.
var river_cells: int = 0  # Number of coarse cells whose drainage qualified as a river.
var river_chains: int = 0  # Number of smoothed source-to-outlet river paths painted.
var max_accumulation: float = 0.0  # Largest upstream cell count found on a non-outlet cell.
var hydrology_msec: int = 0  # Time spent filling basins, routing flow and painting rivers.


# Computes filled drainage directions, accumulates upstream flow and paints the resulting river network.
func generate(heights: PackedFloat32Array) -> void:  # Build the public river masks from the elevation field.
	var started_msec: int = Time.get_ticks_msec()  # Start timing the drainage solve.
	var resolution: int = TerrainProfile.TEXTURE_RESOLUTION  # Full raster side length used for sampling and painting.
	var cell_count: int = COARSE_RESOLUTION * COARSE_RESOLUTION  # Number of coarse drainage cells.
	river_mask = PackedByteArray()  # Start with an empty mask so the generation can be repeated safely.
	river_mask.resize(resolution * resolution)  # One coverage byte for every full-resolution terrain texel.
	bank_mask = PackedByteArray()  # Start with an empty bank-corridor mask so generation can be repeated safely.
	bank_mask.resize(resolution * resolution)  # One bank-corridor byte per full-resolution terrain texel.
	river_cells = 0  # Reset the diagnostic count for repeated generation.
	river_chains = 0  # Reset the smoothed path count for repeated generation.
	max_accumulation = 0.0  # Reset the diagnostic maximum for repeated generation.
	var coarse_heights: PackedFloat32Array = _sample_coarse_heights(heights, resolution)  # Downsample elevation onto drainage centers.
	var visited: PackedByteArray = PackedByteArray()  # Tracks cells already claimed by the rising water frontier.
	visited.resize(cell_count)  # One visited state byte per coarse cell.
	var filled_heights: PackedFloat32Array = PackedFloat32Array()  # Elevation after depressions are filled to their spill level.
	filled_heights.resize(cell_count)  # One filled elevation per coarse cell.
	var downstream: PackedInt32Array = PackedInt32Array()  # Receiver cell chosen for each drained land cell.
	downstream.resize(cell_count)  # One integer receiver per coarse cell.
	downstream.fill(-1)  # Mark every cell as an outlet until the flood assigns a receiver.
	var accumulation: PackedFloat32Array = PackedFloat32Array()  # Upstream contributing cell count for each cell.
	accumulation.resize(cell_count)  # One accumulation value per coarse cell.
	var visit_order: PackedInt32Array = PackedInt32Array()  # Non-outlet cells in the order they were claimed by the flood.
	var frontier: TerrainMinHeap = TerrainMinHeap.new()  # Minimum heap that always expands the lowest available edge.
	for row: int in range(COARSE_RESOLUTION):  # Seed outlets from every boundary and every flooded basin.
		for column: int in range(COARSE_RESOLUTION):  # Scan each coarse cell in the row.
			var cell: int = (row << COARSE_SHIFT) | column  # Pack row and column into one integer index.
			var is_boundary: int = int(row == 0 or column == 0 or row == COARSE_RESOLUTION - 1 or column == COARSE_RESOLUTION - 1)  # Map edges drain out of the playable terrain.
			var is_water: int = int(coarse_heights[cell] < TerrainProfile.SEA_LEVEL)  # Existing lakes and ocean cells act as outlets.
			if is_boundary + is_water > 0:  # Seed any cell that can receive flow without a further downhill step.
				visited[cell] = 1  # Mark the outlet as already part of the frontier.
				filled_heights[cell] = coarse_heights[cell]  # Outlets keep their original surface height.
				frontier.push(coarse_heights[cell], cell)  # Add the outlet to the priority queue.
	while frontier.size() > 0:  # Flood the remaining land from lowest to highest spill elevation.
		var current: int = frontier.pop()  # Remove the lowest frontier cell.
		var frontier_height: float = frontier.popped_key  # Read its effective filled elevation.
		var current_row: int = current >> COARSE_SHIFT  # Recover the row from the packed index.
		var current_column: int = current & COARSE_MASK  # Recover the column from the packed index.
		for offset: Vector2i in NEIGHBOR_OFFSETS:  # Visit all eight possible downhill directions.
			var neighbor_row: int = current_row + offset.y  # Row of the candidate receiver.
			var neighbor_column: int = current_column + offset.x  # Column of the candidate receiver.
			if neighbor_row < 0 or neighbor_row >= COARSE_RESOLUTION or neighbor_column < 0 or neighbor_column >= COARSE_RESOLUTION:  # Reject positions outside the grid.
				continue  # Skip this neighbor because it has no cell.
			var neighbor: int = (neighbor_row << COARSE_SHIFT) | neighbor_column  # Pack the neighbor coordinates.
			if visited[neighbor] > 0:  # Never revisit a cell already claimed by a lower frontier path.
				continue  # Leave the earlier drainage assignment intact.
			visited[neighbor] = 1  # Claim the neighbor for the rising frontier.
			var spill_height: float = maxf(coarse_heights[neighbor], frontier_height)  # Fill any depression up to the current spill level.
			filled_heights[neighbor] = spill_height  # Store the effective filled elevation.
			downstream[neighbor] = current  # Route water from the neighbor toward the lower frontier cell.
			accumulation[neighbor] = 1.0  # Each newly drained land cell contributes one unit of local runoff.
			visit_order.append(neighbor)  # Remember the claim order for reverse accumulation.
			frontier.push(spill_height, neighbor)  # Add the neighbor to the frontier.
	for order_index: int in range(visit_order.size() - 1, -1, -1):  # Process cells from highest to lowest so every upstream total is ready first.
		var cell_index: int = visit_order[order_index]  # Drainage cell currently passing its accumulated flow onward.
		var receiver_cell: int = downstream[cell_index]  # Receiver selected by the priority flood.
		accumulation[receiver_cell] += accumulation[cell_index]  # Add this cell's entire upstream basin to its receiver.
	var river_flags: PackedByteArray = PackedByteArray()  # Integer flags marking coarse cells that belong to a river.
	river_flags.resize(cell_count)  # Zero means no river and one means river channel.
	for order_index: int in range(visit_order.size()):  # Inspect every non-outlet cell to decide where rivers exist.
		var cell_index: int = visit_order[order_index]  # Drainage cell being tested against the river threshold.
		var upstream_cells: float = accumulation[cell_index]  # Volume of runoff collected above this cell.
		if upstream_cells > max_accumulation:  # Track the largest finite river flow for diagnostics.
			max_accumulation = upstream_cells  # Keep the running maximum.
		if upstream_cells >= RIVER_ACCUMULATION_THRESHOLD:  # Qualifying cells become visible river channels.
			river_flags[cell_index] = 1  # Mark this cell as a river channel.
			river_cells += 1  # Count one more coarse cell contributing to a river network.
	var upstream_links: PackedByteArray = PackedByteArray()  # Number of qualifying river cells directly draining into each cell.
	upstream_links.resize(cell_count)  # Byte counts are ample because a cell has at most eight neighbors.
	for order_index: int in range(visit_order.size()):  # Count river-to-river links to find each path's source.
		var cell_index: int = visit_order[order_index]  # Drainage cell being inspected as a donor.
		if river_flags[cell_index] == 0:  # Non-river cells do not feed any river chain.
			continue  # Skip cells outside the river network.
		var receiver_cell: int = downstream[cell_index]  # Receiver selected for this river cell.
		if receiver_cell >= 0 and river_flags[receiver_cell] > 0:  # Only another channel cell counts as an upstream river link.
			upstream_links[receiver_cell] += 1  # Record one more river donor entering the receiver.
	for order_index: int in range(visit_order.size()):  # Trace one smooth curve from every river source to its outlet.
		var cell_index: int = visit_order[order_index]  # Candidate source cell.
		if river_flags[cell_index] == 0 or upstream_links[cell_index] > 0:  # Start only where a channel has no river donor above it.
			continue  # Interior river cells are painted as parts of their source chains.
		_paint_river_chain(cell_index, downstream, accumulation, river_flags, resolution)  # Smooth and rasterize this complete drainage path.
		river_chains += 1  # Count one more rendered river curve.
	hydrology_msec = Time.get_ticks_msec() - started_msec  # Record total time spent on the drainage solve.


# Samples coarse drainage-cell heights from the centers of full-resolution blocks.
func _sample_coarse_heights(heights: PackedFloat32Array, resolution: int) -> PackedFloat32Array:  # Build the routing grid without allocating an image.
	var coarse: PackedFloat32Array = PackedFloat32Array()  # Result buffer for the coarse grid.
	coarse.resize(COARSE_RESOLUTION * COARSE_RESOLUTION)  # One float per coarse drainage cell.
	var texel_step: int = resolution >> COARSE_SHIFT  # Integer block size in texels, four for the current profile.
	var half_step: int = texel_step >> 1  # Offset from a block corner to its center texel.
	for row: int in range(COARSE_RESOLUTION):  # Visit every coarse row.
		var texel_row: int = row * texel_step + half_step  # Center texel row inside this coarse cell.
		var texel_row_offset: int = texel_row * resolution  # Starting full-resolution buffer index for the center row.
		var coarse_row_offset: int = row << COARSE_SHIFT  # Starting coarse buffer index for this row.
		for column: int in range(COARSE_RESOLUTION):  # Visit every coarse column.
			var texel_column: int = column * texel_step + half_step  # Center texel column inside this coarse cell.
			coarse[coarse_row_offset | column] = heights[texel_row_offset + texel_column]  # Copy the center elevation into the routing grid.
	return coarse  # Hand the sampled grid back to the flood solver.


# Computes the antialiased draw radius for a river carrying the supplied upstream cell count.
func _river_radius_texels(upstream_cells: float, resolution: int) -> float:  # Translate flow volume into a clamped stroke radius.
	var width_in_coarse_cells: float = RIVER_WIDTH_BASE + RIVER_WIDTH_GAIN * sqrt(maxf(upstream_cells, 0.0))  # Wider basins produce wider rivers with diminishing growth.
	var texels_per_coarse_cell: float = float(resolution) / float(COARSE_RESOLUTION)  # Scale coarse widths to full-resolution pixels.
	var radius_texels: float = width_in_coarse_cells * 0.5 * texels_per_coarse_cell  # Convert diameter in coarse cells to radius in texels.
	return minf(radius_texels, RIVER_MAX_RADIUS_TEXELS)  # Cap very large rivers so valleys remain visible.


# Traces one river from its source through every receiver to the outlet, then paints its smoothed curve.
func _paint_river_chain(source_cell: int, downstream: PackedInt32Array, accumulation: PackedFloat32Array, river_flags: PackedByteArray, resolution: int) -> void:  # Build and draw one complete river polyline.
	var texels_per_coarse_cell: float = float(resolution) / float(COARSE_RESOLUTION)  # Full-resolution spacing between coarse cell centers.
	var points: PackedVector2Array = PackedVector2Array()  # Control points at coarse cell centers along the downstream path.
	var radii: PackedFloat32Array = PackedFloat32Array()  # River half-width in texels at each control point.
	var current_cell: int = source_cell  # Begin at the highest qualifying channel cell.
	var step_count: int = 0  # Guard against malformed cycles.
	while current_cell >= 0 and step_count < MAX_CHAIN_STEPS:  # Follow receivers until an outlet is reached.
		step_count += 1  # Count this downstream step.
		var current_row: int = current_cell >> COARSE_SHIFT  # Coarse row of the current channel cell.
		var current_column: int = current_cell & COARSE_MASK  # Coarse column of the current channel cell.
		points.append(Vector2((float(current_column) + 0.5) * texels_per_coarse_cell, (float(current_row) + 0.5) * texels_per_coarse_cell))  # Append the channel cell's center in texels.
		radii.append(_river_radius_texels(accumulation[current_cell], resolution))  # Append the river radius carried by this cell.
		var receiver_cell: int = downstream[current_cell]  # Receiver selected by the priority flood.
		if receiver_cell < 0:  # A missing receiver means this cell is already an outlet.
			break  # The path is complete.
		if river_flags[receiver_cell] == 0:  # Stop at the first non-river outlet such as a lake, ocean or map edge.
			var receiver_row: int = receiver_cell >> COARSE_SHIFT  # Coarse row of the outlet cell.
			var receiver_column: int = receiver_cell & COARSE_MASK  # Coarse column of the outlet cell.
			points.append(Vector2((float(receiver_column) + 0.5) * texels_per_coarse_cell, (float(receiver_row) + 0.5) * texels_per_coarse_cell))  # Append the outlet center so the river visibly meets the water body.
			radii.append(_river_radius_texels(maxf(accumulation[current_cell], accumulation[receiver_cell]), resolution))  # Taper the mouth using combined accumulated flow.
			break  # The downstream path ends at this outlet.
		current_cell = receiver_cell  # Continue to the next channel cell.
	if points.size() < 2:  # A one-point chain cannot form a segment.
		return  # Nothing to draw for this source.
	var smoothed: Dictionary = _smooth_polyline(points, radii)  # Round the coarse drainage turns into a graceful curved river.
	var smooth_points: PackedVector2Array = smoothed["points"]  # Retrieve the smoothed points from the O(1) bundle.
	var smooth_radii: PackedFloat32Array = smoothed["radii"]  # Retrieve the matching interpolated radii.
	for point_index: int in range(smooth_points.size() - 1):  # Paint every segment of the smoothed curve.
		var start_point: Vector2 = smooth_points[point_index]  # Start texel coordinate of the segment.
		var end_point: Vector2 = smooth_points[point_index + 1]  # End texel coordinate of the segment.
		_stamp_river_segment(start_point.x, start_point.y, end_point.x, end_point.y, smooth_radii[point_index], smooth_radii[point_index + 1], resolution)  # Rasterize the antialiased river reach and its bank corridor.


# Applies repeated Chaikin corner cutting while carrying river widths smoothly along the curve.
func _smooth_polyline(points: PackedVector2Array, radii: PackedFloat32Array) -> Dictionary:  # Produce rounded polylines and interpolated stroke radii.
	var current_points: PackedVector2Array = points  # Working copy of the control points.
	var current_radii: PackedFloat32Array = radii  # Working copy of the matching radii.
	for pass_index: int in range(RIVER_SMOOTHING_PASSES):  # Apply the requested number of smoothing passes.
		var point_count: int = current_points.size()  # Number of control points before this pass.
		if point_count < 2:  # Degenerate lines need no smoothing.
			break  # Leave the original one-point path unchanged.
		var next_points: PackedVector2Array = PackedVector2Array()  # Smoothed points produced by this pass.
		var next_radii: PackedFloat32Array = PackedFloat32Array()  # Matching smoothed radii.
		next_points.append(current_points[0])  # Preserve the exact headwater endpoint.
		next_radii.append(current_radii[0])  # Preserve the headwater width.
		for point_index: int in range(point_count - 1):  # Cut each segment at quarter and three-quarter positions.
			var first_point: Vector2 = current_points[point_index]  # Start of the segment being smoothed.
			var second_point: Vector2 = current_points[point_index + 1]  # End of the segment being smoothed.
			var first_radius: float = current_radii[point_index]  # Start width of this segment.
			var second_radius: float = current_radii[point_index + 1]  # End width of this segment.
			next_points.append(first_point.lerp(second_point, 0.25))  # First quarter cut point.
			next_radii.append(lerpf(first_radius, second_radius, 0.25))  # Width at the first cut point.
			next_points.append(first_point.lerp(second_point, 0.75))  # Second three-quarter cut point.
			next_radii.append(lerpf(first_radius, second_radius, 0.75))  # Width at the second cut point.
		next_points.append(current_points[point_count - 1])  # Preserve the exact outlet endpoint.
		next_radii.append(current_radii[point_count - 1])  # Preserve the river-mouth width.
		current_points = next_points  # Adopt the newly rounded point list for the next pass.
		current_radii = next_radii  # Adopt the matching radii for the next pass.
	return {"points": current_points, "radii": current_radii}  # Bundle the two buffers for O(1) named access.


# Paints one tapered, antialiased river segment and its wider riparian corridor into the masks.
func _stamp_river_segment(start_x: float, start_y: float, end_x: float, end_y: float, start_radius: float, end_radius: float, resolution: int) -> void:  # Rasterize one already-smoothed reach between texel coordinates.
	var largest_radius: float = maxf(start_radius, end_radius) + RIVER_BANK_EXTENSION_TEXELS  # Bounding box padding covers both the river and its damp bank corridor.
	var min_x: int = maxi(0, int(floor(minf(start_x, end_x) - largest_radius - 1.0)))  # First texel column touched by the reach.
	var max_x: int = mini(resolution - 1, int(ceil(maxf(start_x, end_x) + largest_radius + 1.0)))  # Last texel column touched by the reach.
	var min_y: int = maxi(0, int(floor(minf(start_y, end_y) - largest_radius - 1.0)))  # First texel row touched by the reach.
	var max_y: int = mini(resolution - 1, int(ceil(maxf(start_y, end_y) + largest_radius + 1.0)))  # Last texel row touched by the reach.
	var direction_x: float = end_x - start_x  # Horizontal component of the reach direction.
	var direction_y: float = end_y - start_y  # Vertical component of the reach direction.
	var length_squared: float = maxf(direction_x * direction_x + direction_y * direction_y, 0.000001)  # Squared length with a safe minimum.
	for texel_y: int in range(min_y, max_y + 1):  # Scan the capsule bounding box row by row.
		var sample_y: float = float(texel_y) + 0.5  # Sample at the texel center for consistent coverage.
		var relative_y: float = sample_y - start_y  # Vertical offset from the segment start.
		var row_offset: int = texel_y * resolution  # Starting buffer index for this raster row.
		for texel_x: int in range(min_x, max_x + 1):  # Scan every texel column inside the bounding box.
			var sample_x: float = float(texel_x) + 0.5  # Sample at the texel center.
			var relative_x: float = sample_x - start_x  # Horizontal offset from the segment start.
			var projection: float = clampf((relative_x * direction_x + relative_y * direction_y) / length_squared, 0.0, 1.0)  # Closest point along the capsule centerline.
			var closest_x: float = start_x + direction_x * projection  # X coordinate of the closest centerline point.
			var closest_y: float = start_y + direction_y * projection  # Y coordinate of the closest centerline point.
			var distance_x: float = sample_x - closest_x  # Horizontal distance from the texel center to the centerline.
			var distance_y: float = sample_y - closest_y  # Vertical distance from the texel center to the centerline.
			var distance: float = sqrt(distance_x * distance_x + distance_y * distance_y)  # Euclidean distance to the capsule skeleton.
			var local_radius: float = lerpf(start_radius, end_radius, projection)  # Taper the stroke between start and end widths.
			var coverage: float = clampf(local_radius + 0.5 - distance, 0.0, 1.0)  # One-texel soft edge provides antialiasing.
			var mask_index: int = row_offset + texel_x  # Final index into the full-resolution masks.
			if coverage > 0.0:  # Write the water channel wherever the stroke covers this texel.
				var coverage_byte: int = int(coverage * 255.0)  # Convert the coverage into a mask byte.
				if coverage_byte > river_mask[mask_index]:  # Keep the strongest overlapping stroke at junctions.
					river_mask[mask_index] = coverage_byte  # Write the improved antialiased coverage.
			var bank_coverage: float = clampf((local_radius + RIVER_BANK_EXTENSION_TEXELS + 0.5 - distance) / RIVER_BANK_EXTENSION_TEXELS, 0.0, 1.0) * RIVER_BANK_STRENGTH  # Fade a wider damp corridor outward from the river edge.
			if bank_coverage > 0.0:  # Only write the corridor where its coverage is nonzero.
				var bank_byte: int = int(bank_coverage * 255.0)  # Convert corridor coverage into an unsigned byte.
				if bank_byte > bank_mask[mask_index]:  # Keep the strongest overlapping corridor at confluences.
					bank_mask[mask_index] = bank_byte  # Store the improved riparian corridor strength.

@tool
class_name DungeonGeneration extends Node3D

@onready var grid_map_dungeon : GridMap = $GridMapDungeon
@onready var grid_map_entities : GridMap = $GridMapEntities

@export var start : bool = false : set = set_start
func set_start(_val : bool) -> void:
	generate()
	
@export_category("Dungeon Settings")
@export var border_size : int = 20 : set = set_border_size
func set_border_size(val : int) -> void:
	border_size = val
	if Engine.is_editor_hint():
		visualize_border()
@export_multiline var custom_seed : String = "" : set = set_seed
func set_seed(val : String) -> void:
	custom_seed = val
	seed(val.hash())
@export_range(0, 1) var survival_chance : float = 0.25
@export var room_amount : int = 4
@export var room_margin : int = 1
@export var room_recursion : int = 15
@export var min_room_size : int = 2
@export var max_room_size : int = 4
@export var max_enemies : int = 5
@export var max_ammo_pickups : int = 10
@export var ammo_recursion : int = 15
@export var enemy_recursion : int = 15
@export_category("References")
@export var dungeon_mesh : DungeonMesh
@export var dungeon_entities : DungeonEntities
@export var nav_region : NavigationRegion3D

var room_tiles : Array[PackedVector3Array] = []
var room_positions : PackedVector3Array = []
var room_rectangle : Array[Rect2i] = []


func _ready() -> void:
	generate()


func visualize_border():
	if grid_map_dungeon or grid_map_entities:
		grid_map_dungeon.clear()
		grid_map_entities.clear()
	
	for i in range(-1, border_size + 1):
		grid_map_dungeon.set_cell_item(Vector3i(i, 0, -1), 3)
		grid_map_dungeon.set_cell_item(Vector3i(i, 0, border_size), 3)
		grid_map_dungeon.set_cell_item(Vector3i(border_size, 0, i), 3)
		grid_map_dungeon.set_cell_item(Vector3i(-1, 0, i), 3)


func generate():
	room_tiles.clear()
	room_positions.clear()
	room_rectangle.clear()
	if custom_seed : set_seed(custom_seed)
	
	#if Engine.is_editor_hint():
	visualize_border()
	
	for i in room_amount:
		visualize_room(room_recursion)
	
	visualize_elevator_entrance()
	visualize_elevator_exit()
	
	var packed_v2_pos : PackedVector2Array = []
	var del_graph : AStar2D = AStar2D.new()
	var mst_graph : AStar2D = AStar2D.new()
	
	for p in room_positions:
		packed_v2_pos.append(Vector2(p.x, p.z))
		del_graph.add_point(del_graph.get_available_point_id(),Vector2(p.x, p.z))
		mst_graph.add_point(mst_graph.get_available_point_id(),Vector2(p.x, p.z))
	
	var delaunay : Array = Array(Geometry2D.triangulate_delaunay(packed_v2_pos))
	
	for i in delaunay.size() / 3:
		var point1 : int = delaunay.pop_front()
		var point2 : int = delaunay.pop_front()
		var point3 : int = delaunay.pop_front()
		del_graph.connect_points(point1, point2)
		del_graph.connect_points(point2, point3)
		del_graph.connect_points(point1, point3)
	
	var visited_points : PackedFloat32Array = []
	visited_points.append(randi() % room_positions.size())
	while visited_points.size() != mst_graph.get_point_count():
		var possible_connections : Array[PackedInt32Array] = []
		for vp in visited_points:
			for c in del_graph.get_point_connections(vp):
				if not visited_points.has(c):
					var connection : PackedInt32Array = [vp, c]
					possible_connections.append(connection)
					
		var rand_connection : PackedInt32Array = possible_connections.pick_random()
		for pc in possible_connections:
			if packed_v2_pos[pc[0]].distance_squared_to(packed_v2_pos[pc[1]]) <\
			packed_v2_pos[rand_connection[0]].distance_squared_to(packed_v2_pos[rand_connection[1]]):
				rand_connection = pc
			
		visited_points.append(rand_connection[1])
		mst_graph.connect_points(rand_connection[0], rand_connection[1])
		del_graph.disconnect_points(rand_connection[0], rand_connection[1])
	
	var hallway_graph : AStar2D = mst_graph
		
	for p in del_graph.get_point_ids():
		for c in del_graph.get_point_connections(p):
			if c > p:
				var kill : float = randf()
				if survival_chance > kill:
					hallway_graph.connect_points(p, c)
						
		visualize_hallways(hallway_graph)
	
	for i in max_enemies:
		visualize_enemies(enemy_recursion)
	
	for i in max_ammo_pickups:
		visualize_ammo(ammo_recursion)
	
	dungeon_mesh.create_dungeon()
	dungeon_entities.create_entities()
	nav_region.bake_navigation_mesh()


func visualize_room(recursion : int):
	if not recursion > 0:
		return
		
	var width : int = randi_range(min_room_size, max_room_size)
	var height : int = randi_range(min_room_size, max_room_size)
	
	var starting_pos : Vector3i
	starting_pos.x = randi_range(0, border_size - width)
	starting_pos.z = randi_range(0, border_size - height)
	
	for r in range(-room_margin, height + room_margin):
		for c in range(-room_margin, width + room_margin):
			var pos : Vector3i = starting_pos + Vector3i(c, 0, r)
			if grid_map_dungeon.get_cell_item(pos) == 0:
				visualize_room(recursion-1)
				return
	
	var room : PackedVector3Array = []
	for r in height:
		for c in width:
			var pos : Vector3i = starting_pos + Vector3i(c, 0, r)
			grid_map_dungeon.set_cell_item(pos, 0)
			room.append(pos)
	room_tiles.append(room)
	
	var avg_x : float = starting_pos.x + (float(width) / 2)
	var avg_z : float = starting_pos.z + (float(height) / 2)
	var pos : Vector3 = Vector3(avg_x, 0, avg_z)
	room_positions.append(pos)
	room_rectangle.append(Rect2i(starting_pos.x, starting_pos.z, width, height))


func visualize_enemies(recursion : int):
	if not recursion > 0:
		return
	
	var rand_room : Array = room_tiles[randi_range(1, room_tiles.size() - 1)]
	var rand_tile : Vector3i = rand_room[randi_range(0, rand_room.size() - 1)]
	if not grid_map_entities.get_cell_item(rand_tile) == -1 or grid_map_dungeon.get_cell_item(rand_tile) == 2:
		visualize_enemies(recursion - 1)
		return
	
	grid_map_entities.set_cell_item(rand_tile, 4)


func visualize_ammo(recursion : int):
	if not recursion > 0:
		return
	
	var rand_room : Array = room_tiles[randi_range(1, room_tiles.size() - 1)]
	var rand_tile : Vector3i = rand_room[randi_range(0, rand_room.size() - 1)]
	if not grid_map_entities.get_cell_item(rand_tile) == -1 or grid_map_dungeon.get_cell_item(rand_tile) == 2:
		visualize_enemies(recursion - 1)
		return
	
	grid_map_entities.set_cell_item(rand_tile, randi_range(5, 7))


func visualize_hallways(hallway_graph : AStar2D):
	var hallways : Array[PackedVector3Array] = []
	
	for p in hallway_graph.get_point_ids():
		for c in hallway_graph.get_point_connections(p):
			if c > p:
				var room_from : PackedVector3Array = room_tiles[p]
				var room_to : PackedVector3Array = room_tiles[c]
				var tile_from : Vector3 = room_from[0]
				var tile_to : Vector3 = room_to[0]
				for t in room_from:
					if t.distance_squared_to(room_positions[c]) <\
					tile_from.distance_squared_to(room_positions[c]):
						tile_from = t
				for t in room_to:
					if t.distance_squared_to(room_positions[p]) <\
					tile_to.distance_squared_to(room_positions[p]):
						tile_to = t
				var hallway : PackedVector3Array = [tile_from, tile_to]
				hallways.append(hallway)
				grid_map_dungeon.set_cell_item(tile_from,2)
				grid_map_dungeon.set_cell_item(tile_to,2)
	
	var astar : AStarGrid2D = AStarGrid2D.new()
	astar.size = Vector2i.ONE * border_size
	astar.update()
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	
	for t in grid_map_dungeon.get_used_cells_by_item(0):
		astar.set_point_solid(Vector2i(t.x, t.z))
	
	for h in hallways:
		var pos_from : Vector2i = Vector2i(h[0].x, h[0].z)
		var pos_to : Vector2i = Vector2i(h[1].x, h[1].z)
		var hall : PackedVector2Array = astar.get_point_path(pos_from, pos_to)
		
		for t in hall:
			var pos : Vector3i = Vector3i(t.x, 0, t.y)
			if grid_map_dungeon.get_cell_item(pos) < 0:
				grid_map_dungeon.set_cell_item(pos, 1)


func visualize_elevator_entrance():
	var pos : Vector3i
	pos.x = randi_range(room_rectangle[0].position.x + 1, room_rectangle[0].position.x + room_rectangle[0].size.x - 2)
	pos.z = randi_range(room_rectangle[0].position.y + 1, room_rectangle[0].position.y + room_rectangle[0].size.y - 2)
	grid_map_entities.set_cell_item(pos, 8)
	
	
func visualize_elevator_exit():
	var pos : Vector3i
	pos.x = randi_range(room_rectangle[-1].position.x + 1, room_rectangle[-1].position.x + room_rectangle[-1].size.x - 2)
	pos.z = randi_range(room_rectangle[-1].position.y + 1, room_rectangle[-1].position.y + room_rectangle[-1].size.y - 2)
	grid_map_entities.set_cell_item(pos, 9)

extends TestCase
## Table geometry helpers for both table shapes.


func _arena(shape: ArenaDef.TableShape, size: Vector2) -> Arena:
	var def := ArenaDef.new()
	def.table_shape = shape
	def.table_size = size
	var arena := Arena.build(def)
	add_child(arena)
	return arena


func test_rect_geometry() -> void:
	var arena := _arena(ArenaDef.TableShape.RECT, Vector2(6.0, 10.0))
	check(arena.is_over_table(Vector3(2.9, 1.0, -4.9)))
	check(not arena.is_over_table(Vector3(3.1, 0.0, 0.0)))
	check(not arena.is_over_table(Vector3(2.9, 0.0, 0.0), 0.5), "margin shrinks the table")
	check_near(arena.distance_to_edge(Vector3(1.0, 0.0, 0.0), Vector3.RIGHT), 2.0)
	check_near(arena.distance_to_edge(Vector3.ZERO, Vector3(1.0, 0.0, 1.0)), 3.0 * sqrt(2.0))
	check_eq(arena.distance_to_edge(Vector3(9.0, 0.0, 0.0), Vector3.LEFT), INF)
	check(arena.clamp_to_table(Vector3(9.0, 1.5, -9.0), 0.5).is_equal_approx(Vector3(2.5, 1.5, -4.5)))


func test_round_geometry() -> void:
	var arena := _arena(ArenaDef.TableShape.ROUND, Vector2(8.0, 0.0))
	check(arena.is_over_table(Vector3(0.0, 0.0, 3.9)))
	check(not arena.is_over_table(Vector3(3.0, 0.0, 3.0)))
	check_near(arena.distance_to_edge(Vector3(1.0, 0.0, 0.0), Vector3.RIGHT), 3.0)
	check_near(arena.distance_to_edge(Vector3(1.0, 0.0, 0.0), Vector3.LEFT), 5.0)
	check_eq(arena.distance_to_edge(Vector3(9.0, 0.0, 0.0), Vector3.LEFT), INF)
	check(arena.clamp_to_table(Vector3(0.0, 0.5, 9.0), 1.0).is_equal_approx(Vector3(0.0, 0.5, 3.0)))


func test_spot_free_and_reset_props() -> void:
	var def := ArenaDef.new()
	var prop := ObstaclePlacement.new()
	prop.pushable = true
	prop.position = Vector2(1.0, 0.0)
	def.obstacles.append(prop)
	var arena := Arena.build(def)
	add_child(arena)
	var pens: Array[PenBody] = []
	for i in 2:
		var pen := PenBody.new()
		pen.setup(PenDef.new(), i, null, null, arena)
		add_child(pen)
		pen.place(Vector3(-2.0, 0.0, 3.0 - i * 6.0), 0.0)
		pens.append(pen)
	await wait_physics(3)
	check(not arena.is_spot_free(Vector3(1.0, 0.0, 0.0), 0.0, pens[0]), "inside the prop")
	check(not arena.is_spot_free(Vector3(-2.0, 0.0, -3.0), 0.0, pens[0]), "inside the other pen")
	check(arena.is_spot_free(Vector3(-2.5, 0.0, -3.0), 0.0, pens[0]), "beside the other pen")
	check(not arena.is_spot_free(Vector3(-2.5, 0.0, -3.0), 0.0, pens[0], 0.8), "too close to the other pen")
	check(arena.is_spot_free(pens[0].global_position, 0.0, pens[0]), "own spot never blocks")
	var body: RigidBody3D = arena.find_children("*", "RigidBody3D", true, false)[0]
	var start := body.global_position
	body.linear_velocity = Vector3(3.0, 0.0, 0.0)
	await wait_physics(30)
	check(body.global_position.distance_to(start) > 0.2, "prop slides")
	arena.reset_props()
	await wait_physics(3)
	check(body.global_position.distance_to(start) < 0.05, "prop is back")

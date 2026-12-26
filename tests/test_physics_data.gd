extends TestCase
## Every pen, skin and arena file loads and is usable.


func _check_ids(items: Array, dir_path: String, minimum: int) -> void:
	var seen := {}
	check(items.size() >= minimum, "%s has %d entries, wanted %d" % [dir_path, items.size(), minimum])
	check_eq(items.size(), _count_files(dir_path), "every file in %s loads" % dir_path)
	for item: Resource in items:
		var id: StringName = item.get("id")
		check(id != &"", "%s has an empty id" % item.resource_path)
		check(not seen.has(id), "duplicate id %s" % id)
		seen[id] = true


func _count_files(dir_path: String) -> int:
	return Array(DirAccess.get_files_at(dir_path)).filter(func(f: String) -> bool: return f.ends_with(".tres")).size()


func test_pens_load() -> void:
	_check_ids(Catalog.pens, Catalog.PENS_DIR, 6)
	for def in Catalog.pens:
		check(def.default_skin != null, "%s has no default skin" % def.id)
		check(def.skins.size() >= 2, "%s has too few skins" % def.id)
		check(def.skins.has(def.default_skin), "%s default skin not in its list" % def.id)


func test_skins_load() -> void:
	_check_ids(Catalog.skins, Catalog.SKINS_DIR, 12)


func test_arenas_load_and_build() -> void:
	_check_ids(Catalog.arenas, Catalog.ARENAS_DIR, 5)
	for def in Catalog.arenas:
		var arena := Arena.build(def)
		add_child(arena)
		await wait_physics(2)
		for player in 2:
			var pen := PenBody.new()
			pen.setup(Catalog.default_pen(), player, null, null, arena)
			add_child(pen)
			var spawn := arena.get_spawn_position(player)
			check(arena.is_over_table(spawn, 0.5), "%s spawn %d too close to the edge" % [def.id, player])
			check(arena.is_spot_free(spawn, arena.get_spawn_yaw(player), pen), "%s spawn %d is blocked" % [def.id, player])
			pen.free()
		arena.free()

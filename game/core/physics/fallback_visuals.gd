class_name FallbackVisuals
extends RefCounted
## Plain but on-style stand-ins (flat colour + ink outline) used whenever a model,
## material or backdrop is missing, so new data is playable before the art exists.

## Tip cone length as a multiple of the pen's radius.
const TIP_LENGTH_RATIO := 3.0
const SUN_ANGLE_DEG := Vector3(-55.0, 35.0, 0.0)


## Barrel + cone tip, sized from the def, tip towards -Z.
static func pen(def: PenDef, color: Color) -> Node3D:
	var root := Node3D.new()
	var tip_length := def.radius * TIP_LENGTH_RATIO
	var barrel := CapsuleMesh.new()
	barrel.radius = def.radius
	barrel.height = maxf(def.length - tip_length, def.radius * 2.0)
	root.add_child(_part(barrel, color, tip_length * 0.5))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = def.radius
	tip.height = tip_length
	var tip_part := _part(tip, Style.YELLOW, (tip_length - def.length) * 0.5)
	root.add_child(tip_part)
	return root


## Flat-coloured material with the standard ink outline.
static func inked(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.next_pass = outline()
	return material


## Inverted-hull ink outline for any mesh, used as a next_pass.
static func outline() -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Style.INK
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = Style.WORLD_OUTLINE
	return ink


## Sun + flat purple sky for arenas without a backdrop scene.
static func backdrop() -> Node3D:
	var root := Node3D.new()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = SUN_ANGLE_DEG
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Style.PURPLE_DEEP
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Style.PURPLE
	root.add_child(world)
	return root


static func _part(mesh: Mesh, color: Color, z: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = inked(color)
	# Capsules and cylinders stand along Y; lie them down so their top faces -Z.
	part.rotation.x = -PI * 0.5
	part.position.z = z
	return part

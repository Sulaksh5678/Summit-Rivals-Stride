extends Spatial
var camera
var quality = 0
var track = null

func surface(color, metallic = 0.0, roughness = 0.6, emissive = false):
	var m = SpatialMaterial.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	m.flags_unshaded = emissive
	return m

func block(pos, dimensions, material):
	var mesh = CubeMesh.new()
	mesh.size = dimensions
	var node = MeshInstance.new()
	node.mesh = mesh
	node.material_override = material
	node.translation = pos
	node.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func setup(tier):
	quality = tier
	var env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if get_parent().transparent_bg else Environment.BG_COLOR
	env.background_color = Color("111b2b")
	env.ambient_light_color = Color("c5d8ef")
	env.ambient_light_energy = 0.85
	var e = WorldEnvironment.new()
	e.environment = env
	add_child(e)
	if not get_parent().transparent_bg: build_room()
	build_lighting()

func build_room():
	var floor_mat = surface(Color("263344"), 0.25, 0.48)
	var wall = surface(Color("162235"), 0.1, 0.8)
	var trim = surface(Color("35465b"), 0.2, 0.55)
	var blue = surface(Color("44a8ff"), 0.0, 1.0, true)
	var white = surface(Color("c9e7ff"), 0.0, 1.0, true)
	block(Vector3(0,-0.21,0),Vector3(42,0.4,42),floor_mat)
	for side in [-1,1]:
		block(Vector3(side*12,3,0),Vector3(0.3,6,24),wall)
		block(Vector3(0,3,side*12),Vector3(24,6,0.3),wall)
		for j in range(-2,3):
			block(Vector3(side*11.8,3,j*4.0),Vector3(0.1,5.6,0.15),blue)
			block(Vector3(j*4.0,3,side*11.8),Vector3(0.15,5.6,0.1),blue)
		block(Vector3(side*3.8,0.008,0),Vector3(0.065,0.012,8.0),blue)
		block(Vector3(0,0.008,side*4.0),Vector3(7.6,0.012,0.065),blue)
		block(Vector3(side*4.5,5.6,0),Vector3(1.2,0.08,10.0),white)
		block(Vector3(side*7.0,0.005,0),Vector3(0.04,0.01,19.0),trim)
func build_lighting():
	var sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(-44,-35,0)
	sun.light_color = Color("e3efff")
	sun.light_energy = 1.05
	add_child(sun)
	var fill = DirectionalLight.new()
	fill.rotation_degrees = Vector3(-26,145,0)
	fill.light_color = Color("8bbaff")
	fill.light_energy = 0.6
	add_child(fill)
	camera = Camera.new()
	camera.near = 0.1
	camera.far = 75
	add_child(camera)
	camera.current = true

func update_weather(_clock):
	pass

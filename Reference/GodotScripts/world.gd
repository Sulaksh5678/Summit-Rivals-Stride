extends Spatial
const Batch = preload("res://scripts/mesh_batch.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SRMLoader = preload("res://scripts/srm_loader.gd")
const CHUNK = 96
const ImportedMap = preload("res://scripts/imported_map.gd")

var track
var quality = 0
var sun
var env
var pieces = {}
var road_mat
var soil_mat
var colors
var glow_mat
var signs
var supplies = {}
var last_chunk = - 999
var camera
var dust_pool = []
var dust_cursor = 0
var dust_timer = 0.0
var tex_cache = {}
var prop_grandstand
var circuit_props = {}
var prop_lamp
var crossings = {}
var weather_mesh
var weather_rng = []

func load_hd_texture(filename, repeat = true):
	if tex_cache.has(filename): return tex_cache[filename]
	var file = File.new()
	if file.open("res://assets/texture/" + filename, File.READ) != OK: return null
	var bytes = file.get_buffer(file.get_len())
	file.close()
	var img = Image.new()
	if img.load_jpg_from_buffer(bytes) == OK:
		if quality == 0 and img.get_width() > 512:
			img.resize(512, int(512.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
		var itex = ImageTexture.new()
		var flags = Texture.FLAG_FILTER | Texture.FLAG_MIPMAPS | Texture.FLAG_ANISOTROPIC_FILTER
		if repeat: flags |= Texture.FLAG_REPEAT
		itex.create_from_image(img, flags)
		tex_cache[filename] = itex
		return itex
	return null

func texture_named(name):
	var suffix = "_lo" if quality < 2 else ""
	var tex = load("res://assets/texture/" + name + suffix + ".jpg")
	if not name.begins_with("sky"):
		tex.flags = Texture.FLAG_REPEAT | Texture.FLAG_FILTER | Texture.FLAG_MIPMAPS | Texture.FLAG_ANISOTROPIC_FILTER
	return tex

func mat(tex = null, vertex_colors = false):
	var m = SpatialMaterial.new()
	if tex != null: m.albedo_texture = tex
	m.vertex_color_use_as_albedo = vertex_colors
	m.vertex_color_is_srgb = true
	m.params_cull_mode = SpatialMaterial.CULL_DISABLED
	m.roughness = 0.90
	return m

func setup(course, tier, staged = false):
	track = course
	quality = tier

	# Realistic HD Road & Terrain Textures
	var soil_tex = load_hd_texture("hd_soil_autumn.jpg", true) if track.id == 0 and quality >= 1 else texture_named(track.data[8])
	if soil_tex == null: soil_tex = texture_named(track.data[8])
	soil_mat = mat(soil_tex, true)

	var road_tex_name = "highway_asphalt_1k.jpg"
	if track.id in [2, 7, 12]: road_tex_name = "hd_road_snow.jpg"
	if quality >= 2:
		road_tex_name = "road_alpine_2k.jpg" if track.id in [2,7,12] else ("highway_wet_2k.jpg" if track.id == 4 else "highway_asphalt_2k.jpg")
	var road_tex = load_hd_texture(road_tex_name, true) if quality >= 1 else load_hd_texture("highway_asphalt_1k.jpg", true)
	if road_tex == null: road_tex = texture_named(track.data[9])
	road_mat = mat(road_tex, true)
	road_mat.roughness = 0.65
	road_mat.metallic = 0.02
	road_mat.metallic_specular = 0.38
	if quality >= 2:
		var normal_tex = load_hd_texture("normal_" + road_tex_name, true)
		if normal_tex != null:
			road_mat.normal_enabled = true
			road_mat.normal_texture = normal_tex
			road_mat.normal_scale = 0.55

	colors = mat(null, true)
	colors.roughness = 0.72
	colors.metallic = 0.08
	glow_mat = SpatialMaterial.new()
	glow_mat.vertex_color_use_as_albedo = true
	glow_mat.vertex_color_is_srgb = true
	glow_mat.flags_unshaded = true
	glow_mat.params_cull_mode = SpatialMaterial.CULL_DISABLED

	signs = mat(load("res://assets/texture/banner.png"))
	signs.params_cull_mode = SpatialMaterial.CULL_BACK

	var sky = PanoramaSky.new()
	var hd_sky = load_hd_texture("hd_autumn_sky.jpg", false) if track.id in [5] and quality >= 1 else null
	sky.panorama = hd_sky if hd_sky != null else texture_named("sky_" + ["orbita", "drakensberg_solitary_mountain", "alps_field", "table_mountain_2", "rolling_hills", "drakensberg_solitary_mountain", "orbita", "alps_field", "orbita", "drakensberg_solitary_mountain"][2 if track.id == 12 else track.id % 10])
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if quality < 2 else Sky.RADIANCE_SIZE_128

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_sky = sky
	env.background_sky_rotation_degrees = Vector3(0, 74 + track.id * 28, 0)
	env.ambient_light_color = Color("efe4d4") if track.id == 0 else Color("e2ebe5")
	env.ambient_light_energy = 0.74
	env.ambient_light_sky_contribution = 0.62

	env.fog_enabled = true
	env.fog_color = Color("d8b994") if track.id == 0 else Color(track.data[11])
	env.fog_sun_color = Color("ffe0a8") if track.id == 0 else Color(track.data[10])
	env.fog_sun_amount = 0.42
	env.fog_depth_begin = 72.0 if quality == 0 else 145.0
	env.fog_depth_end = [285.0, 470.0, 680.0, 900.0][quality]
	env.fog_depth_curve = 0.90

	if track.id in [4, 7]:
		env.fog_color = Color(track.data[11])
		env.fog_depth_begin = 45.0
		env.fog_depth_end = 340.0 if track.id == 4 else 470.0
		env.ambient_light_energy = 0.60
		road_mat.roughness = 0.28 if track.id == 4 else 0.75
	if quality >= 1:
		env.glow_enabled = true
		env.glow_intensity = 0.52 if quality == 1 else 0.65
		env.glow_bloom = 0.22
		env.glow_hdr_threshold = 0.84
		env.glow_bicubic_upscale = quality >= 2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.10
	env.adjustment_brightness = 1.04

	var e = WorldEnvironment.new()
	e.environment = env
	add_child(e)

	sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(- 32, - 38, 0)
	sun.light_color = Color("ffe6bd") if track.id == 0 else Color(track.data[10])
	sun.light_energy = 0.68 if track.id == 4 else (0.49 if track.id == 7 else 1.22)
	sun.shadow_enabled = quality >= 2
	sun.directional_shadow_mode = DirectionalLight.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0 if quality == 2 else 85.0
	sun.shadow_bias = 0.045
	add_child(sun)

	camera = Camera.new()
	camera.near = 0.35
	camera.far = [340.0, 560.0, 820.0, 1100.0][quality]
	add_child(camera)
	camera.current = true

	prop_grandstand = SRMLoader.load_srm("res://assets/models/prop_grandstand.srm", [colors, colors, colors, glow_mat])
	prop_lamp = SRMLoader.load_srm("res://assets/models/prop_lamp.srm", [colors, colors, colors, glow_mat])
	if track.loop_length > 0.0:
		for prop in ["grandStandCovered", "billboardLow", "flagCheckersSmall"]:
			circuit_props[prop] = SRMLoader.load_srm("res://assets/models/kenney_" + prop + ".srm", [colors])
		var infield = MeshInstance.new()
		var plane = PlaneMesh.new()
		plane.size = Vector2(620, 620)
		infield.mesh = plane
		infield.translation.y = -14.0
		infield.material_override = soil_mat
		add_child(infield)
	if staged: yield(get_tree(), "idle_frame")
	if track.imported:
		var imported_scene = Spatial.new()
		imported_scene.name = "UploadedMap"
		add_child(imported_scene)
		var result = ImportedMap.populate(imported_scene,track.id,quality,staged)
		if result is GDScriptFunctionState: result = yield(result, "completed")
		if not result: push_error("Imported map assets could not be read")
	init_dust_pool()
	if quality > 0: init_weather()

func init_dust_pool():
	var shader=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : hint_color;
uniform float opacity = 0.0;
uniform float seed = 0.0;
uniform vec2 size = vec2(1.0);
void vertex() {
	VERTEX.xy *= size;
	MODELVIEW_MATRIX = mat4(vec4(1,0,0,0), vec4(0,1,0,0), vec4(0,0,1,0), MODELVIEW_MATRIX[3]);
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float mist(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),u.x),u.y);
}
void fragment() {
	vec2 p = UV-0.5;
	float noise = 0.68*mist(UV*4.0+seed)+0.32*mist(UV*11.0-seed);
	float boundary = 1.0-smoothstep(0.0,0.48,length(p)*(1.15-0.42*noise));
	ALBEDO = tint.rgb * (0.73 + 0.31*noise + 0.18*UV.y);
	ALPHA = opacity * boundary * boundary * (0.30+0.70*noise);
}
"""
	var mesh=QuadMesh.new()
	var pool_size=[24,36,64,80][quality]
	for i in range(pool_size):
		var material=ShaderMaterial.new()
		material.shader=shader
		material.set_shader_param("seed",float(i)*0.731)
		var node=MeshInstance.new()
		node.mesh=mesh
		node.material_override=material
		node.cast_shadow=GeometryInstance.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=2.0
		node.visible=false
		add_child(node)
		dust_pool.append({"node":node,"material":material,"age":0.0,"duration":0.0,"velocity":Vector3.ZERO,"strength":0.0})

func emit_dust(position, velocity, dirt, strength):
	var puff=dust_pool[dust_cursor]
	dust_cursor=(dust_cursor+1)%dust_pool.size()
	puff.node.translation=position
	puff.node.visible=true
	puff.age=0.0
	puff.duration=(0.82 if dirt else 0.58)+0.09*sin(float(dust_cursor))
	puff.velocity=velocity
	puff.strength=strength
	puff.material.set_shader_param("size",Vector2(0.38,0.24))
	puff.material.set_shader_param("opacity",0.0)
	puff.material.set_shader_param("tint",Color("c5a57f") if dirt else Color("d7dde2"))

func update_dust(dt, cars, objects):
	if dust_pool.empty(): return
	dust_timer-=dt
	if dust_timer<=0.0:
		dust_timer=[0.09,0.07,0.047,0.038][quality]
		for i in range(min(cars.size(),objects.size())):
			var c=cars[i]
			var car=objects[i]
			if not car.visible or not c.grounded or abs(c.v)<7.0: continue
			var dirt=abs(c.lane)>track.width-0.55
			var slip=abs(c.side)
			if not dirt and not c.drifting and slip<3.6: continue
			var strength=clamp(0.18+slip*0.055+abs(c.v)*0.002,0.18,0.62)
			var basis=car.global_transform.basis
			var bounds=Catalog.BODY_BOUNDS[c.type]
			for side in [-1,1]:
				var position=car.translation+basis.z*bounds[1]*0.66+basis.x*side*bounds[0]*0.76
				var road=track.road_coords(c.s,position)
				position.y=track.mesh_surface_at(road.x,road.y,position)+0.18
				emit_dust(position,-basis.z*clamp(c.v*0.045,-2.5,2.5)+basis.x*(side*0.32+c.side*0.10)+Vector3.UP*0.48,dirt,strength)
	for puff in dust_pool:
		if not puff.node.visible: continue
		puff.age+=dt
		var t=puff.age/puff.duration
		if t>=1.0:
			puff.node.visible=false
			continue
		puff.node.translation+=puff.velocity*dt*(1.0-t*0.6)
		var size=lerp(0.38,2.35,t)
		puff.material.set_shader_param("size",Vector2(size,size*lerp(0.52,0.78,t)))
		puff.material.set_shader_param("opacity",puff.strength*smoothstep(0.0,0.14,t)*pow(1.0-t,1.45))

func prepare_start(s):
	var index = int(floor(s / CHUNK))
	last_chunk = index
	for k in range(index-2, index+[2,3,5,6][quality]+1):
		if not pieces.has(k): make_chunk(k)
		yield(get_tree(), "idle_frame")

func advance(s, instant = false, menu = false):
	var index = int(floor(s / CHUNK))
	if index == last_chunk and not instant:
		if not menu and fposmod(s,float(CHUNK))>float(CHUNK)*0.50:
			var next_chunk = index+[2,3,5,6][quality]+1
			if not pieces.has(next_chunk) and next_chunk*CHUNK<track.length_m+8: make_chunk(next_chunk)
		return
	last_chunk = index
	var first = index - (1 if menu else 2)
	var last = index + (2 if menu else [2, 3, 5, 6][quality])
	for k in pieces.keys():
		if k < first or k > last:
			pieces[k].queue_free()
			pieces.erase(k)
	for k in range(first, last + 1):
		if not pieces.has(k): make_chunk(k)
	for n in supplies.keys():
		if not is_instance_valid(supplies[n]) or int(n) * 180 < (first - 1) * CHUNK or int(n) * 180 > (last + 1) * CHUNK: supplies.erase(n)

func sheet(points, uvs, shades, material, tangents, offsets, road):
	var rows = points.size()
	var columns = points[0].size()
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for z in range(rows):
		for x in range(columns):
			var across = points[z][min(columns - 1, x + 1)] - points[z][max(0, x - 1)]
			var ahead = points[min(rows - 1, z + 1)][x] - points[max(0, z - 1)][x]
			surface.add_normal(across.cross(ahead).normalized())
			surface.add_color(shades[z][x])
			surface.add_uv(uvs[z][x])
			surface.add_vertex(points[z][x])
	for z in range(rows - 1):
		for x in range(columns - 1):
			if not road and offsets[x] >= -track.width and offsets[x + 1] <= track.width:
				continue
			var a = z * columns + x
			var b = a + columns
			var corners = [a,a+1,b,b+1]
			for index in track.CELL_INDICES:
				surface.add_index(corners[index])
	if tangents: surface.generate_tangents()
	return surface.commit()

func terrain(node, start, road):
	var w = track.width
	var offsets = track.road_offsets if road else track.terrain_offsets
	if quality == 0 and not road:
		offsets = track.terrain_offsets
	var verts = []
	var coords = []
	var tones = []
	var step = 2
	var first_row = max(0,track.drive_start()-start) if track.loop_length<=0 else 0
	var last_row = min(CHUNK,track.drive_end()-start) if track.loop_length<=0 else CHUNK
	if last_row <= first_row: return
	for k in range(int(first_row),int(last_row)+1,step):
		var s = start + k
		var v = []
		var u = []
		var c = []
		for l in offsets:
			var p = track.mesh_point(s, l, road)
			if road:
				u.append(Vector2((l + w) / (2 * w), - s / 16.0))
				var edge_shade = 0.07 * pow(abs(l) / w, 2.0)
				c.append(Color.white.darkened(edge_shade))
			else:
				u.append(Vector2(p.x / 14.0, - p.z / 14.0))
				var variation = 0.045 * sin(s * 0.038 + l * 0.13) + 0.026 * cos(s * 0.083 - l * 0.03)
				c.append(Color.white.darkened(clamp(0.05 + variation, 0, 0.18)))
			v.append(p)
		verts.append(v)
		coords.append(u)
		tones.append(c)
	var ins = MeshInstance.new()
	ins.mesh = sheet(verts, coords, tones, road_mat if road else soil_mat, road and quality >= 2, offsets, road)
	ins.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	node.add_child(ins)

func make_chunk(k):
	var node = Spatial.new()
	pieces[k] = node
	add_child(node)
	var start = k * CHUNK
	if track.imported:
		make_imported_chunk(node,start)
		return
	terrain(node, start, false)
	terrain(node, start, true)
	var b = Batch.new(colors)
	var gb = Batch.new(glow_mat)
	var rng = RandomNumberGenerator.new()
	var scenery_chunk = posmod(k, int(track.loop_length / CHUNK)) if track.loop_length > 0.0 else k
	rng.seed = int((scenery_chunk + 200) * 37717 + track.id * 5801)
	for i in range([20, 41, 66, 92][quality]):
		var s = start + rng.randf() * CHUNK
		var side = - 1 if i % 2 == 0 else 1
		var d = track.width + 15.0 + pow(rng.randf(), 1.45) * 25.0
		var p = track.point(s, d * side, true)
		var h = rng.randf_range(4.8, 13.5)
		var rail_clear = true
		for crossing in track.crossings():
			if abs(s - crossing) < 14.0: rail_clear = false
		if not rail_clear: continue
		if track.id in [0, 6, 8]:
			autumn_tree3d(b, p, h, rng)
		elif track.id in [2, 7] or (track.id == 3 and side > 0) or (track.id == 4 and i % 5 == 0):
			tree3d(b, p, h, rng)
		elif track.id in [1, 9] and i % 5 == 0:
			cactus(b, p, h * 0.45, rng)
		elif track.id == 5 and i % 5 == 0:
			basalt(b, p, h * 0.75, rng)
		elif track.id == 4 and i % 3 == 0:
			b.tube(p, p + Vector3(0, 0.65, 0), 0.045, Color("937c48"), 4, 0.36)
		if i % 4 == 0 and not (track.id == 3 and side < 0):
			rock(b, p, rng.randf_range(0.42, 2.4) * (1.55 if track.id in [1, 5] else 1.0), rng)
	if quality >= 2:
		for j in range(22 if quality == 2 else 42):
			var ss = start + rng.randf() * CHUNK
			var side = -1 if j % 2 == 0 else 1
			var edge = side * (track.width + track.shoulder_width + rng.randf_range(1.4, 4.0))
			var pos = track.point(ss, edge, true)
			if track.id in [0, 3, 4]:
				var grass_col = Color("64724a") if track.id != 0 else Color("9d8046")
				for blade in range(4):
					var stem = pos + Vector3(rng.randf_range(-0.18, 0.18), 0.0, rng.randf_range(-0.18, 0.18))
					b.tri(stem - Vector3(0.055,0,0), stem + Vector3(0.055,0,0), stem + Vector3(rng.randf_range(-0.17,0.17),rng.randf_range(0.25,0.55),0.11), grass_col, Vector3.BACK)
			else:
				rock(b, pos, rng.randf_range(0.10, 0.32), rng)
	# Distinct highway architecture in every streamed chunk; no per-window nodes.
	for j in range(2 if quality == 0 else 4):
		var bs = start + 14.0 + j * 23.0
		var side = -1 if j % 2 == 0 else 1
		var skip = false
		for crossing in track.crossings():
			if abs(bs - crossing) < 48.0: skip = true
		if skip: continue
		var pos = track.point(bs, side * (track.width + 17.0 + rng.randf_range(0, 8)), true)
		if track.id in [0, 6, 8]:
			pagoda(b, gb, pos, rng, j == 0)
		elif track.id in [1, 4, 5, 9]:
			city_building(b, gb, pos, rng, quality)
		else:
			road_house(b, gb, pos, rng, track.id in [2, 7])
	draw_barriers(b,gb,start)
	draw_curve_arrows(b,start)
	if track.id == 3:
		var ocean = Color("438999")
		var a = track.point(start, - 100, true)
		var z = track.point(start + CHUNK, - 100, true)
		a.y = track.elevation(start) - 37
		z.y = track.elevation(start + CHUNK) - 37
		b.quad(a, z, z + Vector3(- 580, 0, 0), a + Vector3(- 580, 0, 0), ocean, Vector3.UP)
	
	if track.loop_length > 0.0:
		var lap_start = int(track.loop_length)
		var section = posmod(int(start), lap_start)
		if section == 0:
			for sline in [22.0, 36.0, 50.0]:
				place_circuit_prop(node, "grandStandCovered", start + sline, -1, 1.25)
			for side in [-1, 1]:
				place_circuit_prop(node, "flagCheckersSmall", start + 22.0, side, 0.5)
			for stripe in range(20):
				var lane = -track.width + (stripe + 0.5) * track.width / 10.0
				for row in range(2):
					var col = Color("e9ebed") if (stripe + row) % 2 == 0 else Color("252932")
					road_mark(b, start + 21.0 + row, lane, 1.0, track.width / 10.0, col)
		elif section % (CHUNK * 3) == CHUNK:
			place_circuit_prop(node, "billboardLow", start + 36.0, 1, 0.65)
	if track.loop_length <= 0.0 and start <= 22 and start + CHUNK > 22:
		gate(node, b, gb, 22, true)
		if track.loop_length <= 0.0: place_grandstand(node, 22, 1)
	if start <= track.length_m and start + CHUNK > track.length_m:
		gate(node, b, gb, track.length_m, true)
		if track.loop_length <= 0.0: place_grandstand(node, track.length_m, 1)
	# Paint visible speed hump chevrons and road edge lines on the actual road.
	for ms in range(start, start + CHUNK, 2):
		if ms < 22 or ms > track.length_m: continue
		if ms % 8 == 0:
			for side in [-1, 1]:
				road_mark(b, ms, side * (track.width - 0.22), 1.7, 0.09, Color("d9d9cb"))
	# Four-lane divided highway paint.
		if ms % 10 == 0:
			for lane in [-track.width * 0.5, track.width * 0.5]:
				road_mark(b, ms, lane, 3.6, 0.13, Color("f0eee4"))
		if ms % 4 == 0:
			for lane in [-0.20, 0.20]:
				road_mark(b, ms, lane, 3.9, 0.095, Color("edc85b"))
	for crossing in track.crossings():
		if crossing >= start and crossing < start + CHUNK:
			make_crossing(node, crossing, b, gb)
	# No solid decorative objects or racing curbs inside the driveable corridor.
	if quality >= 1:
		for ls in range(start, start + CHUNK, 48):
			var clear = true
			for crossing in track.crossings():
				if abs(ls - crossing) < 14.0: clear = false
			if not clear: continue
			place_lamp(node, ls, -1 if int(ls / 48) % 2 == 0 else 1)
	var checkpoint = int(ceil(float(start) / 240.0)) * 240
	if checkpoint >= 240 and checkpoint < start + CHUNK and checkpoint < track.length_m - 22: gate(node, b, gb, checkpoint, false)
	var n = int(ceil(float(start) / 180.0))
	if n > 0 and n * 180 < start + CHUNK and n * 180 < track.length_m - 16: make_supply(node, n)
	b.finish(node)
	var gm = gb.finish(node)
	if gm != null: gm.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF

func autumn_tree3d(b, p, h, rng):
	# Forza Horizon 4 style golden-amber, burnt-orange, crimson & deep-green broadleaf canopy trees
	var trunk_h = h * 0.42
	b.tube(p - Vector3.UP * 0.3, p + Vector3.UP * trunk_h, h * 0.048, Color("4f3827"), 5, 0.65)
	var palette = [Color("e29b28"), Color("d46b22"), Color("c74224"), Color("788c34"), Color("f0b83a")]
	var col = palette[int(rng.randf() * palette.size()) % palette.size()]
	var crown = p + Vector3.UP * (trunk_h + h * 0.22)
	b.ellipsoid(crown, Vector3(h * 0.28, h * 0.24, h * 0.28), col, 8, 5)
	b.ellipsoid(crown + Vector3(h * 0.14, - h * 0.06, h * 0.09), Vector3(h * 0.20, h * 0.18, h * 0.20), col.lightened(0.12), 7, 4)
	b.ellipsoid(crown + Vector3(- h * 0.13, h * 0.08, - h * 0.08), Vector3(h * 0.18, h * 0.16, h * 0.18), col.darkened(0.08), 7, 4)

func tree3d(b, p, h, rng):
	var trunk_h = h * 0.28
	var trunk_r = h * 0.045
	b.tube(p - Vector3.UP * 0.3, p + Vector3.UP * trunk_h, trunk_r, Color("5a412c"), 5, 0.72)
	var is_alpine = track.id in [2, 7]
	var base_col = Color("2b5944") if is_alpine else Color("2f6138")
	var tip_col = Color("dce8ef") if is_alpine else Color("4d8842")
	var tiers = 3 if quality < 2 else 4
	var lean = Vector3(rng.randf_range(- 0.15, 0.15), 0, rng.randf_range(- 0.15, 0.15))
	for t in range(tiers):
		var frac = float(t) / float(tiers)
		var y_base = trunk_h * 0.75 + frac * (h * 0.62)
		var cone_h = h * (0.42 - frac * 0.09)
		var cone_r = h * (0.23 - frac * 0.055)
		var col = base_col.linear_interpolate(tip_col, frac * 0.85)
		b.cone(p + Vector3.UP * y_base, cone_h, cone_r, col, 6, lean * frac)

func rock(b, p, size, rng):
	var col = [Color("858173"), Color("a4694f"), Color("969e9c"), Color("8b877a"), Color("888675"), Color("5c5759"), Color("858173"), Color("9eafb9"), Color("898072"), Color("bd8457")][track.id]
	var tip = p + Vector3(size * 0.16, size * rng.randf_range(0.62, 1.08), - size * 0.08)
	var ring = []
	for j in range(7):
		var a = j * TAU / 7 + rng.randf_range(- 0.11, 0.11)
		ring.append(p + Vector3(cos(a) * size, rng.randf_range(0.14, 0.45) * size, sin(a) * size * 0.77))
	for j in range(7):
		var a = ring[j]
		var c = ring[(j + 1) % 7]
		b.tri(tip, a, c, col.lightened(rng.randf_range(0.02, 0.14)), Vector3.UP)
		b.quad(a, c, Vector3(c.x, p.y - 0.4 * size, c.z), Vector3(a.x, p.y - 0.4 * size, a.z), col.darkened(0.1), (a - p).normalized())

func cactus(b, p, h, rng):
	var color = Color("5d7c52")
	b.tube(p, p + Vector3.UP * h, h * 0.068, color, 8, 0.72)
	b.ellipsoid(p + Vector3.UP * h, Vector3(h * 0.052, h * 0.04, h * 0.052), Color("e57a55"), 6, 4)
	for side in [- 1, 1]:
		var a = p + Vector3(0, h * rng.randf_range(0.27, 0.56), 0)
		var n = a + Vector3(h * 0.23 * side, h * 0.1, 0.08)
		b.tube(a, n, h * 0.047, color, 6)
		b.tube(n, n + Vector3.UP * h * 0.28, h * 0.048, color, 6, 0.7)

func basalt(b, p, h, rng):
	for j in range(3):
		var a = p + Vector3(rng.randf_range(- 1, 1), - 0.3, rng.randf_range(- 1, 1))
		b.tube(a, a + Vector3(0.22, h * rng.randf_range(0.32, 1.0), 0.08), h * 0.18, Color("645a58"), 6, 0.88)

func barn(b, p):
	b.box(p + Vector3(0, 2.0, 0), Vector3(7.0, 4.0, 10.0), Color("9e5640"))
	for side in [- 1, 1]: b.box(p + Vector3(side * 1.85, 4.66, 0), Vector3(4.25, 0.2, 10.6), Color("69706b"), Basis(Vector3.BACK, side * - 0.34))
	b.box(p + Vector3(0, 1.5, 5.02), Vector3(2.9, 3.0, 0.18), Color("544d41"))
	b.box(p + Vector3(0, 1.5, 5.12), Vector3(2.5, 0.18, 0.08), Color("e6dfd0"))
	b.tube(p + Vector3(5.2, 0.0, - 2.0), p + Vector3(5.2, 6.2, - 2.0), 1.35, Color("b4bab6"), 10)
	b.cone(p + Vector3(5.2, 6.2, - 2.0), 1.4, 1.42, Color("8a918d"), 10)

func gate(node, b, gb, s, overhead):
	var left = track.point(s, - track.width - track.shoulder_width - 1.5, true)
	var right = track.point(s, track.width + track.shoulder_width + 1.5, true)
	var high = 4.9 if overhead else 3.25
	var along = track.horizontal(s)
	for end in ([] if track.imported else [left, right]):
		b.tube(end, end + Vector3.UP * high, 0.11, Color("2e3532"), 8)
		for stripe in [0, 1, 2]: b.tube(end + Vector3.UP * (0.5 + stripe * 0.43), end + Vector3.UP * (0.72 + stripe * 0.43), 0.115, Color("f57729"), 8)
		gb.ellipsoid(end + Vector3.UP * (high + 0.12), Vector3(0.14, 0.14, 0.14), Color("ffaa33"), 8, 5)
		var a = end + Vector3.UP * (high - 0.2)
		var tip = a + Vector3.UP * 0.15 + along * 0.85
		b.tri(a, tip, a - Vector3.UP * 1.65, Color("f27b39"), Vector3.FORWARD)
	if overhead:
		for stripe in range(16):
			for row in range(2):
				var lane = -track.width + (stripe+0.5)*track.width/8.0
				var col = Color("e9ebed") if (stripe+row)%2 == 0 else Color("252932")
				road_mark(b,s+row*0.65,lane,0.65,track.width/8.0,col)


func road_mark(b, s, lane, length, width, color):
	var pieces = int(ceil(length / 0.5))
	for i in range(pieces):
		var a = s + length * i / pieces
		var z = s + length * (i + 1) / pieces
		var corners = []
		for q in [Vector2(a,lane-width/2),Vector2(z,lane-width/2),Vector2(z,lane+width/2),Vector2(a,lane+width/2)]:
			var p = track.plan_point(q.x,q.y)
			p.y = track.mesh_surface_at(q.x,q.y,p) + 0.045
			corners.append(p)
		b.quad(corners[0],corners[1],corners[2],corners[3],color,Vector3.UP)

func make_supply(node, n):
	# Painted nitro pad: no physical barrel or ring mesh blocking the road.
	var obj = Spatial.new()
	node.add_child(obj)
	var b = Batch.new(glow_mat)
	for line in range(3):
		var s = n*180.0-1.3+line*1.3
		road_mark(b,s,track.supply_lane(n),0.46,2.0,Color("35baff"))
	b.finish(obj)
	supplies[n] = obj

func animate_supplies(_t, consumed):
	for n in supplies.keys():
		var obj = supplies[n]
		if is_instance_valid(obj): obj.visible = n > consumed

func place_circuit_prop(node, key, s, side, size):
	var resource = circuit_props.get(key)
	if resource == null: return
	var m = MeshInstance.new()
	m.mesh = resource["body"]["mesh"]
	m.translation = track.point(s, side * (track.width + 11.0), true)
	m.rotation.y = track.heading(s) + (PI * 0.5 if side > 0 else -PI * 0.5)
	m.scale = Vector3.ONE * size
	m.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	node.add_child(m)

func place_grandstand(node, s, side):
	if prop_grandstand == null or not prop_grandstand.has("body"): return
	var m = MeshInstance.new()
	m.mesh = prop_grandstand["body"]["mesh"]
	m.translation = track.point(s, side * (track.width + 11.5), true)
	m.rotation.y = track.heading(s) + (PI * 0.5 if side > 0 else - PI * 0.5)
	m.scale = Vector3.ONE * 0.85
	node.add_child(m)

func place_lamp(node, s, side):
	if prop_lamp == null or not prop_lamp.has("body"): return
	var m = MeshInstance.new()
	m.mesh = prop_lamp["body"]["mesh"]
	m.translation = track.point(s, side * (track.width + track.shoulder_width + 2.0), true)
	m.rotation.y = track.heading(s) + (PI if side > 0 else 0.0)
	node.add_child(m)

func road_house(b, gb, p, rng, snow):
	var w = rng.randf_range(6.0, 10.0)
	var h = rng.randf_range(3.6, 5.2)
	var d = 6.0
	b.box(p + Vector3(0,h*0.5,0),Vector3(w,h,d),Color("d9c8ae"))
	var roof = Color("e5eff6") if snow else Color("7e4038")
	for side in [-1,1]:
		b.box(p+Vector3(side*w*0.25,h+0.85,0),Vector3(w*0.58,0.22,d+0.9),roof,Basis(Vector3.BACK,-side*0.32))
	for z in [-1,1]:
		for x in [-1.6,1.6]:
			b.box(p+Vector3(x,h*0.65,z*(d*0.5+0.04)),Vector3(1.25,1.45,0.07),Color("354c5d"))
			gb.box(p+Vector3(x,h*0.65,z*(d*0.5+0.09)),Vector3(0.9,1.1,0.035),Color("ffd9a1"))
		b.box(p+Vector3(0,1.1,z*(d*0.5+0.07)),Vector3(1.1,2.2,0.12),Color("514133"))

func city_building(b, gb, p, rng, tier):
	var w = rng.randf_range(7.0, 12.0)
	var floors = rng.randi_range(4, 12)
	var h = floors * 2.8
	var d = 9.0
	b.box(p+Vector3(0,h/2,0),Vector3(w,h,d),Color("8b9eab").linear_interpolate(Color("434f63"),rng.randf()))
	b.box(p+Vector3(0,h+0.24,0),Vector3(w+0.5,0.48,d+0.5),Color("536274"))
	for f in range(floors):
		var y = 1.55+f*2.8
		for side in [-1,1]:
			b.box(p+Vector3(side*(w/2+0.02),y,0),Vector3(0.06,1.6,d-0.6),Color("283e56"))
			for z in [-1,1]:
				b.box(p+Vector3(0,y,z*(d/2+0.04)),Vector3(w-0.65,1.55,0.05),Color("314b66"))
				if tier >= 1:
					for x in [-0.29,0.0,0.29]:
						gb.box(p+Vector3(x*w,y,z*(d/2+0.08)),Vector3(w*0.14,1.15,0.025),Color("e9cfa4") if rng.randf()>0.6 else Color("52768c"))

func pagoda(b, gb, p, rng, tall):
	var levels = 3 if tall else 2
	for i in range(levels):
		var w = 8.8-i*1.75
		var y = i*3.25
		b.box(p+Vector3(0,y+1.35,0),Vector3(w,2.7,w*0.82),Color("e6d3ae"))
		for x in [-1,1]:
			for z in [-1,1]:
				b.box(p+Vector3(x*w*0.46,y+1.35,z*w*0.38),Vector3(0.25,2.7,0.25),Color("9c352a"))
			b.box(p+Vector3(x*w*0.25,y+2.95,0),Vector3(w*0.72,0.24,w*1.04),Color("34444d"),Basis(Vector3.BACK,-x*0.29))
		for z in [-1,1]:
			gb.box(p+Vector3(0,y+1.42,z*w*0.415),Vector3(w*0.61,0.95,0.06),Color("e3a96a"))
		b.box(p+Vector3(0,y+3.18,0),Vector3(w*0.12,0.23,w*0.92),Color("243541"))
	b.tube(p+Vector3(0,levels*3.25,0),p+Vector3(0,levels*3.25+1.7,0),0.12,Color("e3b55b"),8,0.15)

func make_crossing(node, crossing, b, gb):
	var origin = track.point(crossing)
	var basis = Basis(Vector3.UP, track.heading(crossing))
	# Rails and sleepers extend across the full shoulder, not just the asphalt.
	for z in [-0.8,0.8]:
		b.box(origin+basis.xform(Vector3(0,0.015,z)),Vector3(110.0,0.04,0.13),Color("b8c3cd"),basis)
	for i in range(-34,35):
		b.box(origin+basis.xform(Vector3(i*1.5,-0.03,0)),Vector3(0.26,0.07,3.05),Color("524a43"),basis)
	var root = Spatial.new()
	node.add_child(root)
	root.translation = origin
	root.rotation.y = track.heading(crossing)
	var train = Spatial.new()
	root.add_child(train)
	var tb = Batch.new(colors)
	var tl = Batch.new(glow_mat)
	for i in range(6):
		var x = -i*11.0
		tb.box(Vector3(x,1.95,0),Vector3(10.5,3.35,2.75),Color("e5e7e7"))
		tb.box(Vector3(x,2.85,0),Vector3(10.6,0.35,2.79),Color("c52c37"))
		for z in [-1,1]:
			for wx in [-3.4,-1.7,0,1.7,3.4]:
				tb.box(Vector3(x+wx,2.15,z*1.39),Vector3(1.3,0.95,0.04),Color("233f58"))
			for ax in [-3.5,3.5]:
				tb.tube(Vector3(x+ax,0.55,z*0.86),Vector3(x+ax,0.55,z*1.12),0.43,Color("343b45"),12)
	for z in [-0.85,0.85]:
		tl.box(Vector3(5.28,1.65,z),Vector3(0.06,0.42,0.38),Color("f9f7d7"))
	tb.finish(train)
	tl.finish(train)
	var arms = []
	var span = track.width + track.shoulder_width + 0.85
	for z in [-8.0,8.0]:
		var pole = Vector3(-span,0,z)
		var gate = Spatial.new()
		root.add_child(gate)
		gate.translation = pole + Vector3.UP*1.18
		var arm = Batch.new(colors)
		for i in range(12):
			var width = span*2.0/12.0
			arm.box(Vector3((i+0.5)*width,0,0),Vector3(width,0.19,0.18),Color("e22d35") if i%2==0 else Color("f5f1e9"))
		arm.finish(gate)
		arms.append(gate)
		for side in [-1,1]:
			var pp = Vector3(side*span,0,z)
			b.box(origin+basis.xform(pp+Vector3.UP*1.3),Vector3(0.22,2.6,0.22),Color("e7e4de"),basis)
			gb.box(origin+basis.xform(pp+Vector3.UP*2.45),Vector3(0.45,0.35,0.38),Color("ff342a"),basis)
	crossings[crossing] = [root,train,arms]
	animate_crossings(0.0)

func animate_crossings(t):
	for crossing in crossings.keys():
		var item = crossings[crossing]
		if not is_instance_valid(item[0]):
			crossings.erase(crossing)
			continue
		var phase = track.crossing_phase(t,crossing)
		item[1].visible = phase >= 2.0 and phase < 17.0
		item[1].translation.x = -150.0 + (phase-2.0)*25.0
		for arm in item[2]:
			arm.rotation.z = 0.0 if phase < 19.0 else PI*0.5

func init_weather():
	if not (track.id in [2,4,7]): return
	var material = SpatialMaterial.new()
	material.flags_unshaded = true
	material.flags_transparent = true
	material.albedo_color = Color(0.70,0.83,1.0,0.55) if track.id == 4 else Color(0.95,0.97,1.0,0.85)
	var drop = CubeMesh.new()
	drop.size = Vector3(0.025,0.64,0.025) if track.id == 4 else Vector3(0.065,0.065,0.065)
	drop.material = material
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = drop
	mm.instance_count = [80,150,260,420][quality]
	weather_mesh = MultiMeshInstance.new()
	weather_mesh.multimesh = mm
	weather_mesh.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(weather_mesh)
	var rng = RandomNumberGenerator.new()
	rng.seed = 777+track.id
	for i in range(mm.instance_count):
		weather_rng.append(Vector3(rng.randf_range(-23,23),rng.randf_range(0,19),rng.randf_range(-25,25)))

func update_weather(t):
	if weather_mesh == null: return
	weather_mesh.translation = camera.translation
	var mm = weather_mesh.multimesh
	var speed = 16.0 if track.id == 4 else 2.8
	for i in range(weather_rng.size()):
		var p = weather_rng[i]
		var pos = Vector3(p.x + sin(t*0.9+i)*0.7, fposmod(p.y-t*speed,19.0)-5.0,p.z)
		mm.set_instance_transform(i,Transform(Basis(Vector3.BACK,0.13 if track.id==4 else 0.0),pos))

func make_imported_chunk(node,start):
	if start >= track.length_m + 8 or start + CHUNK <= -8: return
	# Render precisely the same road triangles used for tire and chassis support.
	terrain(node,start,false)
	terrain(node,start,true)
	var b = Batch.new(colors)
	var gb = Batch.new(glow_mat)
	for s in range(max(0,start),min(int(track.length_m),start+CHUNK),4):
		road_mark(b,s,0.0,2.3,0.11,Color("eee8cc"))
		for side in [-1,1]:
			road_mark(b,s,side*(track.width-0.18),3.8,0.10,Color("f3f0e6"))
	draw_barriers(b,gb,start)
	draw_curve_arrows(b,start)
	if start <= 22 and start+CHUNK > 22: gate(node,b,gb,22,true)
	if start <= track.length_m and start+CHUNK > track.length_m: gate(node,b,gb,track.length_m,true)
	var checkpoint = int(ceil(float(start)/240.0))*240
	if checkpoint >= 240 and checkpoint < start+CHUNK and checkpoint < track.length_m-22:
		gate(node,b,gb,checkpoint,false)
	var supply = int(ceil(float(start)/180.0))
	if supply > 0 and supply*180 < start+CHUNK and supply*180 < track.length_m-16: make_supply(node,supply)
	b.finish(node)
	gb.finish(node)

func draw_barriers(batch, reflectors, start):
	var first = max(start,track.drive_start()) if track.loop_length<=0 else start
	var last = min(start+CHUNK,track.drive_end()) if track.loop_length<=0 else start+CHUNK
	for s in range(first,last,2):
		for side in [-1,1]:
			var faces=track.rail_faces(s,side)
			var normal=-side*track.horizontal(s+1)
			var paint=Color("9ba8ae") if int(s/8)%2==0 else Color("829098")
			batch.tri(faces[0],faces[1],faces[2],paint,normal)
			batch.tri(faces[3],faces[4],faces[5],paint,normal)
			if s%16==0:
				reflectors.box(faces[2]+Vector3.UP*0.025,Vector3(0.12,0.06,0.18),Color("ffbc62"))

func draw_curve_arrows(batch,start):
	for s in range(start,start+CHUNK,32):
		if s<24 or s+32>track.length_m: continue
		var turn=wrapf(track.heading(s+30)-track.heading(s+4),-PI,PI)
		if abs(turn)<0.32: continue
		var side=-sign(turn)
		var points=[]
		for offset in [Vector2(0,-0.16),Vector2(1.7,-0.16),Vector2(1.5,-0.62),Vector2(3.4,0.65),Vector2(1.25,0.91),Vector2(1.6,0.32),Vector2(0,0.16)]:
			var lane=side*offset.y
			var p=track.plan_point(s+offset.x,lane)
			p.y=track.drive_surface(s+offset.x,lane)+0.035
			points.append(p)
		for idx in [[0,1,5],[0,5,6],[1,2,3],[1,3,5],[5,3,4]]:
			batch.tri(points[idx[0]],points[idx[1]],points[idx[2]],Color("ffce65"),Vector3.UP)

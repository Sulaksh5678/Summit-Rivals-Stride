extends Spatial
const Batch = preload("res://scripts/mesh_batch.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SRMLoader = preload("res://scripts/srm_loader.gd")

var body
var wheels = []
var hubs = []
var front_hubs = []
var boost_flames = []
var radius = 0.36
var wheelbase = 1.3
var spin = 0.0
var base_w = 0.93
var paint
var black = Color("1b201f")
var carbon = Color("232729")
var rubber = Color("202322")
var graphite = Color("363d3c")
var silver = Color("cad2ce")
var ivory = Color("ede9d7")
var glass = Color("4b727a")
var caliper_col = Color("d93326")
var kind = 0
var slot = 0
var last_rescue = - 1
var new_pose = true
var last_s = - 9999.0
var render_s = 0.0
var render_lane = 0.0
var render_yaw = 0.0
var wheel_spins = []
var hub_layout = []
var chassis_probes = []
var visual_quality = 0
var ground_shadow
var boost_aura = []

func is_supercar():
	return true

func common_material():
	var sh = Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.56;
	ROUGHNESS = 0.14;
	SPECULAR = 0.95;
	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	vec3 R = reflect(-V, N);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.5);
	// Forza-style multi-band HDR environment reflection (sky + golden horizon + warm ground)
	float ry = clamp(R.y, -1.0, 1.0);
	vec3 zenith = vec3(0.24, 0.52, 0.88);
	vec3 horizon = vec3(1.00, 0.84, 0.58);
	vec3 ground = vec3(0.46, 0.34, 0.22);
	vec3 env_col = ry >= 0.0 ? mix(horizon, zenith, pow(ry, 0.55)) : mix(horizon * 0.72, ground, pow(-ry, 0.45));
	// Sharp sun glint on clearcoat lacquer
	vec3 sun_dir = normalize(vec3(0.42, 0.55, -0.72));
	float sun_spec = pow(max(dot(R, sun_dir), 0.0), 64.0) * 1.45;
	EMISSION = env_col * (0.14 + fres * 0.58) + vec3(1.0, 0.94, 0.82) * sun_spec;
}
"""
	var m = ShaderMaterial.new()
	m.shader = sh
	return m

func matte_material():
	var m = SpatialMaterial.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.52
	m.metallic = 0.28
	m.metallic_specular = 0.70
	m.params_cull_mode = SpatialMaterial.CULL_DISABLED
	return m

func glow_material():
	var m = SpatialMaterial.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.flags_unshaded = true
	m.params_cull_mode = SpatialMaterial.CULL_DISABLED
	return m

func flare_material():
	var m = SpatialMaterial.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.flags_unshaded = true
	m.flags_transparent = true
	m.params_blend_mode = SpatialMaterial.BLEND_MODE_ADD
	m.params_cull_mode = SpatialMaterial.CULL_DISABLED
	return m

func setup(type, index, quality):
	visual_quality = quality
	kind = type
	slot = index
	radius = Catalog.CARS[kind][6]
	base_w = Catalog.PROFILES[kind][0]
	wheelbase = Catalog.PROFILES[kind][1]
	paint = Color(Catalog.CARS[kind][7]) if slot == 0 else Color(Catalog.PAINTS[slot % Catalog.PAINTS.size()])
	if kind == 6: caliper_col = Color("e8b923")
	elif kind == 7: caliper_col = Color("ff6a14")
	elif kind == 8 or kind == 9: caliper_col = Color("e02822")
	elif kind == 10: caliper_col = Color("e8c425")
	elif kind == 11: caliper_col = Color("2882f0")

	body = Spatial.new()
	add_child(body)
	var mat = common_material() if quality >= 1 else matte_material()
	var wmat = matte_material()
	var gmat = glow_material()
	var fmat = flare_material()
	var b = Batch.new(mat)
	var gb = Batch.new(gmat)
	var fb = Batch.new(fmat)

	var low = radius + (0.01 if is_supercar() else 0.09)
	var belt = radius + (0.43 if is_supercar() else 0.64)
	if kind in [9, 10, 19]: belt += 0.12

	var glass_mat = SpatialMaterial.new()
	glass_mat.vertex_color_use_as_albedo = true
	glass_mat.vertex_color_is_srgb = true
	glass_mat.flags_transparent = true
	glass_mat.metallic = 0.72
	glass_mat.roughness = 0.08
	glass_mat.albedo_color = Color(0.75, 0.88, 0.95, 0.78)
	glass_mat.params_cull_mode = SpatialMaterial.CULL_DISABLED

	var srm_path = "res://assets/models/car_%d.srm" % kind
	var srm = null
	if kind in Catalog.IMPORTED_CARS:
		if quality <= 1:
			srm_path = "res://assets/models/car_%d_low.srm" % kind
		# Refinish body paint while preserving wheel, glass and lamp colors.
		srm = SRMLoader.load_srm(srm_path, [mat, wmat, glass_mat, gmat], quality, paint)
	elif kind >= 6 and kind <= 9:
		srm = SRMLoader.load_srm(srm_path, [mat, wmat, glass_mat, gmat], quality, paint)

	if srm != null:
		if srm.has("body"):
			var bm = MeshInstance.new()
			bm.mesh = srm["body"]["mesh"]
			if quality == 0: bm.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
			body.add_child(bm)
		for wkey in ["FL", "FR", "RL", "RR", "RL2", "RR2"]:
			if srm.has(wkey):
				var wp = srm[wkey]
				var hub = Spatial.new()
				hub.translation = wp["center"]
				var measured = closest_wheel_layout(wp["center"])
				hub_layout.append([wp["center"].x, wp["center"].y, wp["center"].z, measured[3]])
				add_child(hub)
				hubs.append(hub)
				if wkey in ["FL", "FR"]: front_hubs.append(hub)
				var wm = MeshInstance.new()
				wm.mesh = wp["mesh"]
				hub.add_child(wm)
				wheels.append(wm)
	else:
		if is_supercar():
			supercar_body(b, gb, fb, low, belt)
		elif kind in [1, 4]:
			open_body(b, low, belt)
			fenders(b)
			details(b, gb, low, belt)
		else:
			shell(b, low, belt)
			fenders(b)
			details(b, gb, low, belt)

		var mesh = b.finish(body)
		if mesh != null and quality == 0: mesh.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		var gmesh = gb.finish(body)
		if gmesh != null: gmesh.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		var fmesh = fb.finish(body)
		if fmesh != null: fmesh.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF

		var wheel_mesh = build_wheel(wmat, quality)
		var cal_mesh = build_caliper(wmat)
		for z in [- wheelbase, wheelbase]:
			for side in [- 1, 1]:
				var hub = Spatial.new()
				hub.translation = Vector3(side * base_w, radius, z)
				hub_layout.append([hub.translation.x, hub.translation.y, hub.translation.z, radius])
				add_child(hub)
				hubs.append(hub)
				if z < 0: front_hubs.append(hub)
				var w = MeshInstance.new()
				w.mesh = wheel_mesh
				hub.add_child(w)
				wheels.append(w)
				if quality >= 1:
					var cal = MeshInstance.new()
					cal.mesh = cal_mesh
					cal.scale.x = side
					hub.add_child(cal)

		if is_supercar():
			supercar_windows(belt, mat)
			plates(belt)
		elif not kind in [1, 4]:
			windows(belt, mat)
			plates(belt)
		else:
			plates(belt)

	register_chassis_probes()

	# Boost exhaust flame cones
	var fl_b = Batch.new(fmat)
	fl_b.cone(Vector3(0, 0, 0), 0.72, 0.11, Color("38b6ff"), 8)
	fl_b.cone(Vector3(0, 0, 0), 0.45, 0.06, Color("fff0aa"), 6)
	var fl_mesh = fl_b.tool.commit()
	for side in [- 1, 1]:
		var fm = MeshInstance.new()
		fm.mesh = fl_mesh
		fm.rotation.x = PI * 0.5
		fm.translation = Vector3(side * 0.38, low + 0.12, wheelbase + 0.75)
		fm.visible = false
		fm.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		body.add_child(fm)
		boost_flames.append(fm)

	# Additive blue rings work with the compatibility renderer, without bloom.
	var shadow = MeshInstance.new()
	ground_shadow = shadow
	var quad = QuadMesh.new()
	quad.size = Vector2(base_w * 3.15, wheelbase * 3.3)
	shadow.mesh = quad
	var sm = SpatialMaterial.new()
	sm.flags_unshaded = true
	sm.flags_transparent = true
	sm.albedo_texture = load("res://assets/texture/contact.png")
	shadow.material_override = sm
	shadow.rotation.x = - PI / 2
	shadow.translation.y = 0.045
	shadow.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)

func closest_wheel_layout(center):
	var best = Catalog.WHEEL_LAYOUTS[kind][0]
	var best_dist = 1.0e20
	for w in Catalog.WHEEL_LAYOUTS[kind]:
		var dist = Vector2(center.x - w[0], center.z - w[2]).length_squared()
		if dist < best_dist:
			best_dist = dist
			best = w
	return best

func build_caliper(mat):
	var b = Batch.new(mat)
	var r = radius * 0.56
	b.box(Vector3(0.03, r * 0.35, - r * 0.55), Vector3(0.08, 0.13, 0.16), caliper_col)
	b.tube(Vector3(- 0.02, 0, 0), Vector3(0.02, 0, 0), r * 0.88, silver, 14)
	return b.tool.commit()

func supercar_body(b, gb, fb, low, belt):
	var z = wheelbase
	var w = base_w
	var rear_col = carbon if kind == 11 else paint
	var specs = [
		[- z - 0.68, Catalog.PROFILES[kind][3], 0.04, - 0.19],
		[- z - 0.50, 0.93, 0.00, - 0.11],
		[- z - 0.12, 1.00, 0.00, - 0.03],
		[- z + 0.35, 0.99, 0.00, 0.03],
		[- 0.25, 0.97, 0.00, 0.05],
		[0.45, 0.99, 0.00, 0.06],
		[z - 0.20, 1.04, 0.01, 0.09],
		[z + 0.25, 1.02, 0.02, 0.07],
		[z + 0.56, 0.94, 0.05, 0.02],
		[z + 0.68, 0.84, 0.08, - 0.02]
	]
	var rings = []
	for spec in specs:
		var wz = w * spec[1]
		var base = low + spec[2]
		var top = belt + spec[3]
		var mid_y = lerp(base, top, 0.45)
		var ring = [
			Vector3(- wz * 0.86, base, spec[0]),
			Vector3(- wz * 1.02, mid_y, spec[0]),
			Vector3(- wz * 0.95, top - 0.05, spec[0]),
			Vector3(- wz * 0.80, top, spec[0]),
			Vector3(wz * 0.80, top, spec[0]),
			Vector3(wz * 0.95, top - 0.05, spec[0]),
			Vector3(wz * 1.02, mid_y, spec[0]),
			Vector3(wz * 0.86, base, spec[0])
		]
		rings.append(ring)

	for j in range(rings.size() - 1):
		var col = rear_col if j >= 5 else paint
		for k in range(8):
			var a = rings[j][k]
			var next = (k + 1) % 8
			var n = Vector3(a.x, a.y - (low + belt) * 0.5, 0)
			if k == 3: n = Vector3.UP
			if k == 7: n = Vector3.DOWN
			var face_col = carbon if k == 7 else col
			b.quad(a, rings[j][next], rings[j + 1][next], rings[j + 1][k], face_col, n)

	for cap in [0, rings.size() - 1]:
		var direction = Vector3.FORWARD if cap == 0 else Vector3.BACK
		var ring = rings[cap]
		var center = (ring[0] + ring[4]) * 0.5
		var ccol = paint if cap == 0 else rear_col
		for i in range(8):
			b.tri(center, ring[i], ring[(i + 1) % 8], ccol, direction)

	b.box(Vector3(0, low + 0.02, - z - 0.62), Vector3(w * 1.92, 0.045, 0.34), carbon)
	for side in [- 1, 1]:
		b.box(Vector3(side * w * 0.96, low + 0.07, - z - 0.50), Vector3(0.05, 0.11, 0.28), carbon)
		b.box(Vector3(side * (w * 0.99), low + 0.03, 0.05), Vector3(0.14, 0.055, z * 1.48), carbon)
		b.box(Vector3(side * (w * 0.98), belt - 0.14, 0.42), Vector3(0.12, 0.24, 0.56), carbon)
		b.box(Vector3(side * (w * 1.03), belt - 0.14, 0.58), Vector3(0.04, 0.25, 0.14), silver if kind == 11 else paint)
		b.tube(Vector3(side * w * 0.85, belt + 0.04, - 0.55), Vector3(side * w * 1.08, belt + 0.14, - 0.46), 0.022, carbon, 5)
		b.box(Vector3(side * w * 1.10, belt + 0.15, - 0.43), Vector3(0.16, 0.075, 0.12), carbon if kind in [7, 10] else paint)

	var c = supercar_cabin()
	var front = c[0]
	var rear = c[1]
	var roof_f = c[2]
	var roof_r = c[3]
	var rh = c[4]
	var roof_col = carbon if kind in [7, 9, 10, 11] else paint
	b.box(Vector3(0, rh + 0.015, (roof_f + roof_r) * 0.5), Vector3(w * 1.24, 0.055, roof_r - roof_f + 0.08), roof_col)

	for side in [- 1, 1]:
		var x = side * w
		var pillar_col = carbon if kind in [7, 11] else paint
		b.tube(Vector3(x * 0.82, belt + 0.02, front), Vector3(x * 0.62, rh, roof_f), 0.044, pillar_col, 6)
		b.tube(Vector3(x * 0.86, belt + 0.03, rear), Vector3(x * 0.62, rh, roof_r), 0.052, rear_col, 6)
		if kind in [6, 7, 8]:
			b.tube(Vector3(x * 0.72, rh - 0.02, roof_r), Vector3(x * 0.84, belt + 0.06, z + 0.38), 0.048, rear_col, 6)

	for i in range(4):
		var lz = lerp(roof_r + 0.18, z + 0.42, float(i) / 3.0)
		b.box(Vector3(0, belt + 0.065, lz), Vector3(w * 0.86, 0.026, 0.075), carbon)
	if kind == 6 or kind == 11:
		b.box(Vector3(0, rh + 0.06, (roof_f + roof_r) * 0.5 + 0.12), Vector3(0.24, 0.08, 0.48), carbon)

	driver(b, Vector3(- 0.31, belt - 0.08, (roof_f + roof_r) * 0.5 - 0.05))

	b.box(Vector3(0, low + 0.06, z + 0.66), Vector3(w * 1.62, 0.15, 0.14), carbon)
	for dx in [- 0.55, - 0.28, 0.0, 0.28, 0.55]:
		b.box(Vector3(dx * w, low + 0.07, z + 0.70), Vector3(0.03, 0.14, 0.14), carbon)

	if kind == 7 or kind == 10:
		for ex in [- 0.16, 0.16]:
			b.tube(Vector3(ex, belt - 0.10 if kind == 7 else low + 0.09, z + 0.55), Vector3(ex, belt - 0.10 if kind == 7 else low + 0.09, z + 0.74), 0.058, silver, 10)
	else:
		for ex in [- 0.56, - 0.41, 0.41, 0.56]:
			b.tube(Vector3(ex * w, low + 0.13, z + 0.56), Vector3(ex * w, low + 0.13, z + 0.74), 0.048, silver, 10)

	var wing_z = z + 0.54
	var wing_y = belt + Catalog.PROFILES[kind][5]
	var wing_w = w * (1.88 if kind in [9, 10] else 1.72)
	b.box(Vector3(0, wing_y, wing_z), Vector3(wing_w, 0.042, 0.28), carbon, Basis(Vector3.RIGHT, 0.12))
	for side in [- 1, 1]:
		b.box(Vector3(side * wing_w * 0.5, wing_y - 0.02, wing_z + 0.02), Vector3(0.035, 0.18, 0.34), paint if kind in [6, 9] else carbon)
		b.box(Vector3(side * w * 0.42, (belt + wing_y) * 0.5, wing_z - 0.03), Vector3(0.038, wing_y - belt, 0.14), carbon)

	if kind == 9:
		for side in [- 1, 1]:
			b.box(Vector3(side * 0.18, low + 0.17, - z - 0.67), Vector3(0.28, 0.24, 0.04), black)
			b.box(Vector3(side * 0.18, low + 0.17, - z - 0.68), Vector3(0.24, 0.20, 0.02), silver)
	elif kind == 11:
		b.box(Vector3(0, low + 0.16, - z - 0.67), Vector3(0.46, 0.24, 0.04), silver)
		b.box(Vector3(0, low + 0.16, - z - 0.68), Vector3(0.38, 0.19, 0.02), black)
	else:
		b.box(Vector3(0, low + 0.14, - z - 0.66), Vector3(w * 1.48, 0.16, 0.04), black)

	# Multi-element LED Headlight Projectors + Anamorphic Lens Flare + Taillights
	var hl = Color("ffffff")
	var tl = Color("ff281c")
	for side in [- 1, 1]:
		b.box(Vector3(side * w * 0.68, belt - 0.12, - z - 0.53), Vector3(w * 0.34, 0.08, 0.12), black)
		gb.box(Vector3(side * w * 0.68, belt - 0.13, - z - 0.57), Vector3(w * 0.29, 0.022, 0.04), hl)
		# 3-dot LED projector array
		for dot in [- 1, 0, 1]:
			gb.ellipsoid(Vector3(side * w * 0.68 + dot * 0.07, belt - 0.095, - z - 0.57), Vector3(0.024, 0.022, 0.02), hl, 6, 4)
		# Forza-style horizontal anamorphic lens flare streak
		fb.box(Vector3(side * w * 0.68, belt - 0.11, - z - 0.59), Vector3(0.85, 0.018, 0.01), Color(0.55, 0.85, 1.0, 0.55))
		if kind in [10, 11]:
			gb.box(Vector3(0, belt - 0.08, z + 0.69), Vector3(w * 1.56, 0.045, 0.03), tl)
		elif kind == 8:
			for off in [0.52, 0.74]:
				gb.box(Vector3(side * w * off, belt - 0.09, z + 0.69), Vector3(0.14, 0.075, 0.03), tl)
		else:
			gb.box(Vector3(side * w * 0.64, belt - 0.09, z + 0.69), Vector3(w * 0.36, 0.055, 0.03), tl)

	if kind == 6:
		var rz = roof_f + 0.08
		b.box(Vector3(0, rh + 0.09, rz), Vector3(0.95, 0.07, 0.11), carbon)
		gb.box(Vector3(0, rh + 0.09, rz - 0.06), Vector3(0.86, 0.045, 0.02), hl)

	for wz in [- wheelbase, wheelbase]:
		for side in [- 1, 1]:
			var inner = side * (base_w - 0.12)
			var outer = side * (base_w + 0.12)
			for i in range(10):
				var a = PI * (0.05 + 0.9 * i / 10.0)
				var a2 = PI * (0.05 + 0.9 * (i + 1) / 10.0)
				var v = Vector3(0, sin(a), cos(a))
				var v2 = Vector3(0, sin(a2), cos(a2))
				var o = Vector3(0, radius, wz)
				var top = radius + 0.085
				var fcol = carbon if kind == 6 else (rear_col if wz > 0 else paint)
				b.quad(o + Vector3(inner, 0, 0) + v * top, o + Vector3(outer, 0, 0) + v * top, o + Vector3(outer, 0, 0) + v2 * top, o + Vector3(inner, 0, 0) + v2 * top, fcol, v + v2)

func supercar_cabin():
	var profile = Catalog.PROFILES[kind]
	var shift = profile[4]
	return [-0.92 + shift, 0.96 + shift, -0.26 + shift, 0.56 + shift, radius + profile[2]]

func supercar_windows(belt, mat):
	var c = supercar_cabin()
	var w = base_w
	var m = mat.duplicate() if mat is SpatialMaterial else matte_material()
	m.flags_transparent = true
	m.metallic = 0.65
	m.roughness = 0.08
	m.albedo_color = Color(0.45, 0.68, 0.78, 0.78)
	var b = Batch.new(m)
	var g = glass
	for cap in [0, 1]:
		var z = c[cap]
		var top = c[cap + 2]
		b.quad(Vector3(- w * 0.78, belt + 0.04, z), Vector3(w * 0.78, belt + 0.04, z), Vector3(w * 0.60, c[4] - 0.02, top), Vector3(- w * 0.60, c[4] - 0.02, top), g, Vector3(0, 0.5, - 1 if cap == 0 else 1))
	for side in [- 1, 1]:
		var x = side * w
		b.quad(Vector3(x * 0.82, belt + 0.04, c[0] + 0.06), Vector3(x * 0.84, belt + 0.04, c[1] - 0.06), Vector3(x * 0.61, c[4] - 0.025, c[3] - 0.03), Vector3(x * 0.61, c[4] - 0.025, c[2] + 0.03), g, Vector3(side, 0.22, 0))
	b.finish(body)

func shell(b, low, belt):
	var z = wheelbase
	var w = base_w
	var rings = []
	for spec in [[- z - 0.61, 0.8, 0.1, - 0.08], [- z - 0.42, 0.98, 0.0, - 0.015], [- z + 0.22, 1.0, 0.0, 0.025], [- 0.46, 1.0, 0.0, 0.07], [z - 0.1, 0.995, 0.0, 0.06], [z + 0.38, 0.96, 0.045, 0.02], [z + 0.53, 0.86, 0.1, - 0.03]]:
		var wz = w * spec[1]
		var base = low + spec[2]
		var top = belt + spec[3]
		var ring = []
		for p in [[- wz * 0.92, base], [- wz, base + 0.1], [- wz, top - 0.095], [- wz * 0.91, top], [wz * 0.91, top], [wz, top - 0.095], [wz, base + 0.1], [wz * 0.92, base]]:
			ring.append(Vector3(p[0], p[1], spec[0]))
		rings.append(ring)
	for j in range(rings.size() - 1):
		for k in range(8):
			var a = rings[j][k]
			var next = (k + 1) % 8
			var n = Vector3(a.x, a.y - (low + belt) * 0.5, 0)
			if k == 3: n = Vector3.UP
			if k == 7: n = Vector3.DOWN
			b.quad(a, rings[j][next], rings[j + 1][next], rings[j + 1][k], paint if k != 7 else black, n)
	for cap in [0, rings.size() - 1]:
		var direction = Vector3.FORWARD if cap == 0 else Vector3.BACK
		var ring = rings[cap]
		var center = (ring[0] + ring[4]) * 0.5
		for i in range(8): b.tri(center, ring[i], ring[(i + 1) % 8], paint, direction)
	var c = cabin(belt)
	var front = c[0]
	var rear = c[1]
	var roof_f = c[2]
	var roof_r = c[3]
	var rh = c[4]
	b.box(Vector3(0, rh + 0.018, (roof_f + roof_r) * 0.5), Vector3(w * 1.48, 0.077, roof_r - roof_f + 0.07), ivory if kind == 0 else paint)
	for side in [- 1, 1]:
		var x = side * w
		for pair in [[Vector3(x * 0.92, belt + 0.045, front), Vector3(x * 0.72, rh, roof_f)], [Vector3(x * 0.92, belt + 0.045, rear), Vector3(x * 0.72, rh, roof_r)]]:
			b.tube(pair[0], pair[1], 0.052, paint, 6)
		var middle = lerp(roof_f, roof_r, 0.58)
		b.tube(Vector3(x * 0.9, belt + 0.05, middle + 0.03), Vector3(x * 0.72, rh, middle), 0.037, black, 5)
		b.box(Vector3(x * 0.995, belt - 0.065, middle + 0.22), Vector3(0.035, 0.041, 0.2), graphite)
		b.tube(Vector3(x * 0.9, belt + 0.12, front + 0.12), Vector3(x * 1.13, belt + 0.24, front + 0.19), 0.027, black)
		b.box(Vector3(x * 1.14, belt + 0.24, front + 0.21), Vector3(0.16, 0.115, 0.16), paint)
		var xx = side * (w + 0.008)
		b.quad(Vector3(xx, belt - 0.26, - 0.78), Vector3(xx, belt - 0.08, - 0.45), Vector3(xx, belt - 0.08, 0.72), Vector3(xx, belt - 0.26, 0.38), ivory, Vector3(side, 0, 0))
	b.tube(Vector3(- w * 0.72, rh, roof_f), Vector3(w * 0.72, rh, roof_f), 0.043, black, 6)
	b.tube(Vector3(- w * 0.88, belt + 0.065, front), Vector3(w * 0.88, belt + 0.065, front), 0.052, black, 6)
	b.box(Vector3(0, belt + 0.04, front + 0.11), Vector3(w * 1.64, 0.12, 0.24), black)
	driver(b, Vector3(- 0.37, belt + 0.02, (roof_f + roof_r) * 0.5))
	if kind == 3 or kind == 5:
		var tail = z + 0.24
		b.box(Vector3(0, belt + 0.072, (rear + tail) * 0.5), Vector3(w * 1.65, 0.086, tail - rear), graphite)
		for xx in [- 0.72, - 0.36, 0, 0.36, 0.72]: b.box(Vector3(xx * w, belt + 0.125, (rear + tail) * 0.5), Vector3(0.027, 0.025, tail - rear), silver)
		for side in [- 1, 1]: b.tube(Vector3(side * w * 0.79, belt + 0.1, tail - 0.05), Vector3(side * w * 0.62, rh - 0.19, roof_r + 0.05), 0.065, black)
	if kind == 0:
		b.box(Vector3(0, rh + 0.1, roof_r + 0.14), Vector3(w * 1.9, 0.07, 0.35), graphite)
	if kind == 2:
		for side in [- 1, 1]: b.tube(Vector3(side * w * 0.58, rh + 0.13, roof_f + 0.08), Vector3(side * w * 0.58, rh + 0.13, roof_r - 0.04), 0.039, graphite)
	for x in [- 0.36, - 0.19]:
		b.quad(Vector3(x, belt - 0.015, - z - 0.42), Vector3(x + 0.105, belt - 0.015, - z - 0.42), Vector3(x + 0.105, belt + 0.073, - 0.47), Vector3(x, belt + 0.073, - 0.47), black, Vector3.UP)
	if kind == 0 or kind == 5:
		var rz = roof_f + 0.12
		b.tube(Vector3(- 0.6, rh + 0.09, rz), Vector3(0.6, rh + 0.09, rz), 0.039, graphite)
		for i in range(4):
			var x = (i - 1.5) * 0.285
			b.tube(Vector3(x, rh + 0.19, rz + 0.06), Vector3(x, rh + 0.19, rz - 0.075), 0.117, black, 12)
			b.tube(Vector3(x, rh + 0.19, rz - 0.076), Vector3(x, rh + 0.19, rz - 0.084), 0.086, Color("e8ddae"), 12)

func cabin(belt):
	match kind:
		2: return [- 0.91, 1.63, - 0.62, 1.41, belt + 0.91]
		3: return [- 1.0, 0.49, - 0.54, 0.38, belt + 0.79]
		5: return [- 0.93, 0.75, - 0.4, 0.47, belt + 0.76]
	return [- 0.95, 1.33, - 0.39, 0.83, belt + 0.68]

func windows(belt, mat):
	var c = cabin(belt)
	var w = base_w
	var m = mat.duplicate() if mat is SpatialMaterial else matte_material()
	m.flags_transparent = true
	m.metallic = 0.4
	m.roughness = 0.2
	m.albedo_color = Color(0.76, 0.87, 0.88, 0.79)
	var b = Batch.new(m)
	var g = glass
	for cap in [0, 1]:
		var z = c[cap]
		var top = c[cap + 2]
		b.quad(Vector3(- w * 0.88, belt + 0.093, z), Vector3(w * 0.88, belt + 0.093, z), Vector3(w * 0.7, c[4] - 0.03, top), Vector3(- w * 0.7, c[4] - 0.03, top), g, Vector3(0, 0.4, - 1 if cap == 0 else 1))
	for side in [- 1, 1]:
		var x = side * w
		b.quad(Vector3(x * 0.909, belt + 0.09, c[0] + 0.07), Vector3(x * 0.909, belt + 0.09, c[1] - 0.07), Vector3(x * 0.712, c[4] - 0.035, c[3] - 0.04), Vector3(x * 0.712, c[4] - 0.035, c[2] + 0.04), g, Vector3(side, 0.12, 0))
	b.finish(body)

func open_body(b, low, belt):
	var w = base_w
	var z = wheelbase
	b.box(Vector3(0, low, - 0.04), Vector3(w * 1.37, 0.25, z * 2.12), graphite)
	b.box(Vector3(0, belt - 0.19, - z + 0.17), Vector3(w * 1.25, 0.4, 0.9), paint)
	b.box(Vector3(0, belt - 0.15, z - 0.1), Vector3(w * 1.45, 0.44, 0.68), paint)
	for side in [- 1, 1]:
		var x = w * side
		var frame = Color("343b38") if kind == 1 else paint
		var pts = [Vector3(x * 0.71, low, - z - 0.18), Vector3(x * 0.75, belt, - 0.85), Vector3(x * 0.64, belt + 0.78, - 0.3), Vector3(x * 0.64, belt + 0.8, 0.68), Vector3(x * 0.77, belt, z + 0.2), Vector3(x * 0.73, low, z + 0.3)]
		for i in range(pts.size() - 1): b.tube(pts[i], pts[i + 1], 0.064, frame, 8)
		b.tube(pts[0], pts[5], 0.069, frame)
		b.tube(pts[1], pts[4], 0.045, frame)
		b.tube(pts[0], pts[3], 0.034, frame)
		b.box(Vector3(x * 0.76, belt - 0.16, 0.08), Vector3(0.08, 0.35, 1.16), paint)
		b.tube(Vector3(- x * 0.64, belt + 0.78, - 0.3), Vector3(x * 0.64, belt + 0.78, - 0.3), 0.05, frame)
	b.box(Vector3(0, belt + 0.8, 0.19), Vector3(w * 1.32, 0.065, 1.02), black if kind == 4 else paint)
	driver(b, Vector3(- 0.12, belt - 0.015, 0.23))
	b.box(Vector3(0, belt - 0.28, z + 0.18), Vector3(0.94, 0.47, 0.67), black)
	for i in range(5): b.box(Vector3(0, belt - 0.06 + i * 0.028, z + 0.1), Vector3(0.77, 0.012, 0.48), silver)

func driver(_b, _pos):
	# Occupants are now separate, selectable meshes.
	pass

# Conservative cockpit envelopes, in local car coordinates.
func driver_bounds():
	if kind == 2:
		return AABB(Vector3(-0.20,0.17,0.02),Vector3(0.40,0.73,0.78))
	if kind == 4:
		return AABB(Vector3(-0.19,0.15,-0.05),Vector3(0.38,0.65,0.72))
	var tops = {6:1.04,7:1.08,8:1.18,9:1.10,10:1.08,11:1.02,12:1.04,13:1.01,17:1.08,18:1.10}
	var c = supercar_cabin()
	var top = min(c[4]-0.085, tops[kind]) if tops.has(kind) else c[4]-0.085
	var cx = -base_w*0.34
	var cz = (c[2]+c[3])*0.5
	return AABB(Vector3(cx-0.24,0.28,cz-0.46),Vector3(0.48,max(0.40,top-0.28),0.92))

func fenders(b):
	for z in [- wheelbase, wheelbase]:
		for side in [- 1, 1]:
			var inner = side * (base_w - 0.11)
			var outer = side * (base_w + 0.155)
			for i in range(10):
				var a = PI * (0.05 + 0.9 * i / 10.0)
				var a2 = PI * (0.05 + 0.9 * (i + 1) / 10.0)
				var v = Vector3(0, sin(a), cos(a))
				var v2 = Vector3(0, sin(a2), cos(a2))
				var o = Vector3(0, radius, z)
				var top = radius + 0.125
				b.quad(o + Vector3(inner, 0, 0) + v * top, o + Vector3(outer, 0, 0) + v * top, o + Vector3(outer, 0, 0) + v2 * top, o + Vector3(inner, 0, 0) + v2 * top, paint if kind != 4 else graphite, v + v2)
				var p = o + Vector3(outer, 0, 0)
				b.quad(p + v * top, p + v2 * top, p + v2 * (top - 0.07), p + v * (top - 0.07), graphite, Vector3(side, 0, 0))

func details(b, gb, low, belt):
	var z = wheelbase
	var w = base_w
	for pair in [[- 1, - z - 0.619], [1, z + 0.539]]:
		var sign_z = pair[0]
		var zz = pair[1]
		b.box(Vector3(0, low + 0.045, zz), Vector3(w * 1.67, 0.19, 0.13), black)
		for side in [- 1, 1]:
			var c = Color("fff5cc") if sign_z < 0 else Color("ff3026")
			b.box(Vector3(w * side * 0.62, belt - 0.161, zz), Vector3(w * 0.3, 0.1, 0.075), graphite)
			gb.box(Vector3(w * side * 0.62, belt - 0.156, zz + 0.044 * sign_z), Vector3(w * 0.245, 0.065, 0.028), c)
	if not kind in [1, 4]:
		b.box(Vector3(0, belt - 0.19, - z - 0.622), Vector3(w * 0.9, 0.18, 0.032), black)
		for i in range(3): b.box(Vector3(0, belt - 0.25 + 0.055 * i, - z - 0.645), Vector3(w * 0.82, 0.013, 0.023), silver)
		b.box(Vector3(0, low + 0.022, z + 0.612), Vector3(0.46, 0.135, 0.015), ivory)
	for side in [- 1, 1]:
		b.box(Vector3(side * (w + 0.014), low + 0.02, 0), Vector3(0.105, 0.125, 1.55), graphite)
		b.box(Vector3(side * w, radius - 0.035, z + 0.4), Vector3(0.28, 0.29, 0.06), black)
	b.tube(Vector3(0.52, low - 0.08, z + 0.25), Vector3(0.52, low - 0.08, z + 0.62), 0.077, silver, 9)

func plates(belt):
	var material = SpatialMaterial.new()
	material.albedo_texture = load("res://assets/texture/plate%d.png" % (slot % 4))
	material.params_cull_mode = SpatialMaterial.CULL_DISABLED
	material.roughness = 0.65
	var b = Batch.new(material)
	for side in [- 1, 1]:
		var x = side * (base_w + 0.018)
		if kind in [1, 4]: x = side * (base_w * 0.76 + 0.046)
		elif is_supercar(): x = side * (base_w * 1.025)
		var z0 = 0.13 if side > 0 else - 0.37
		var z1 = - 0.37 if side > 0 else 0.13
		var top_y = belt - (0.07 if is_supercar() else 0.03)
		var bot_y = top_y - (0.24 if is_supercar() else 0.32)
		b.quad(Vector3(x, top_y, z0), Vector3(x, top_y, z1), Vector3(x, bot_y, z1), Vector3(x, bot_y, z0), Color.white, Vector3(side, 0, 0))
	b.finish(body)

func build_wheel(mat, quality):
	var b = Batch.new(mat)
	var r = radius
	var hw = 0.15 if kind == 0 else (0.175 if is_supercar() else 0.19)
	var slices = [24, 36, 48, 64][quality]
	var profile = [[- 1, 0.72], [- 1.03, 0.86], [- 0.81, 0.98], [- 0.58, 1.0], [0.58, 1.0], [0.81, 0.98], [1.03, 0.86], [1, 0.72]] if is_supercar() else [[- 1, 0.68], [- 1.03, 0.84], [- 0.81, 0.98], [- 0.58, 1.0], [0.58, 1.0], [0.81, 0.98], [1.03, 0.84], [1, 0.68]]
	for i in range(slices):
		var t = TAU * i / slices
		var next = TAU * (i + 1) / slices
		var radial = Vector3(0, cos(t), sin(t))
		var radial2 = Vector3(0, cos(next), sin(next))
		for j in range(profile.size() - 1):
			var p = profile[j]
			var q = profile[j + 1]
			var a = Vector3(p[0] * hw, 0, 0) + radial * r * p[1]
			var c = Vector3(q[0] * hw, 0, 0) + radial2 * r * q[1]
			b.quad(a, Vector3(p[0] * hw, 0, 0) + radial2 * r * p[1], c, Vector3(q[0] * hw, 0, 0) + radial * r * q[1], rubber, Vector3((p[0] + q[0]) * 0.5, radial.y, radial.z))
		for side in [- 1, 1]:
			var center = Vector3(side * hw * 0.96, 0, 0)
			var inner_r = 0.73 if is_supercar() else 0.69
			b.tri(center, center + radial * r * inner_r, center + radial2 * r * inner_r, graphite, Vector3(side, 0, 0))
			var rim = center + Vector3(side * 0.014, 0, 0)
			b.quad(rim + radial * r * inner_r, rim + radial2 * r * inner_r, rim + radial2 * r * (inner_r - 0.08), rim + radial * r * (inner_r - 0.08), silver, Vector3(side, 0, 0))
			if not is_supercar() and (i % 2 == 0 or quality >= 2):
				var tread = Basis(Vector3.RIGHT, t)
				b.box(radial * (r + 0.005) + Vector3(side * hw * 0.51, 0, 0), Vector3(hw * 0.86, 0.024, 0.065), Color("343735"), tread)
	var spokes = [5, 7, 10, 12][kind % 4]
	for side in [- 1, 1]:
		var c = Vector3(side * (hw + 0.019), 0, 0)
		var rim_col = Color("d8ddd9") if is_supercar() else silver
		for j in range(spokes):
			var angle = TAU * j / float(spokes)
			var d = Vector3(0, cos(angle), sin(angle))
			var tangent = Vector3(0, - d.z, d.y)
			var sw = 0.022 if is_supercar() else 0.033
			b.quad(c + d * r * 0.14 - tangent * sw, c + d * r * 0.66 - tangent * (sw * 1.15), c + d * r * 0.65 + tangent * (sw * 0.65), c + d * r * 0.14 + tangent * sw, rim_col, Vector3(side, 0, 0))
		b.tube(c, c + Vector3(side * 0.025, 0, 0), r * 0.16, paint if is_supercar() else graphite, 12)
	return b.tool.commit()

# Cache a conservative underbody footprint before attaching visual effects.
func register_chassis_probes():
	var bounds = AABB()
	var has_mesh = false
	for part in body.get_children():
		if not part is MeshInstance or part.mesh == null: continue
		var part_bounds = part.transform.xform(part.mesh.get_aabb())
		if part_bounds.size.length_squared() <= 0.00001: continue
		bounds = bounds.merge(part_bounds) if has_mesh else part_bounds
		has_mesh = true
	if not has_mesh: return
	if visual_quality==0:
		for sample in [Vector2(0.0,0.0),Vector2(1.0,0.0),Vector2(0.5,0.5),Vector2(0.0,1.0),Vector2(1.0,1.0)]:
			chassis_probes.append(bounds.position+Vector3(bounds.size.x*sample.x,0.0,bounds.size.z*sample.y))
	else:
		for x in [0.0,0.5,1.0]:
			for z in ([0.0,0.5,1.0] if visual_quality==1 else [0.0,0.25,0.5,0.75,1.0]):
				chassis_probes.append(bounds.position+Vector3(bounds.size.x*x,0.0,bounds.size.z*z))

func chassis_lift(track, origin, orientation):
	var lift = 0.0
	for sample in chassis_probes:
		var p = origin + orientation.xform(sample)
		lift = max(lift, track.surface_at_position(render_s, p) + 0.035 - p.y)
	return lift

func pose(track, c, dt, smooth = true, boosting = false):
	var hard = new_pose or last_rescue != c.rescues or abs(last_s - c.s) > 10.0
	var blend = 1.0 if hard or not smooth else 1.0 - exp(- 26.0 * dt)
	var absolute_heading = lerp_angle(track.heading(render_s)-render_yaw,track.heading(c.s)-c.yaw,blend)
	render_s = lerp(render_s,c.s,blend)
	render_yaw = wrapf(track.heading(render_s)-absolute_heading,-PI,PI)
	var visual_limit = track.lane_limit(kind,render_yaw)
	render_lane = clamp(lerp(render_lane,c.lane,blend),-visual_limit,visual_limit)
	var support = Vector3(c.contact_y,c.pitch,c.roll) if c.has("contact_y") else track.support_pose(render_s, render_lane, render_yaw, kind)
	var target = track.point(render_s, render_lane)
	var air = not c.get("grounded", true)
	var actual_support = support
	var lift = max(0.0, c.get("y", actual_support.x) - actual_support.x) if air else 0.0
	target.y = support.x + lift
	translation = target
	rotation = Vector3(c.get("pitch", support.y), track.heading(render_s) - render_yaw, c.get("roll", support.z))
	var orientation = transform.basis
	translation.y += chassis_lift(track, target, orientation)
	target = translation
	if ground_shadow != null:
		ground_shadow.translation = orientation.xform_inv(Vector3.UP * (support.x + 0.045 - target.y))
		ground_shadow.visible = not air or lift < 0.18
	var layout = hub_layout if not hub_layout.empty() else Catalog.WHEEL_LAYOUTS[kind]
	# Each wheel follows the ground independently, including the coach's third axle.
	# Radius is measured from each wheel mesh, not the generic catalog radius.
	while wheel_spins.size() < wheels.size():
		wheel_spins.append(0.0)
	var vertical = orientation.xform_inv(Vector3.UP)
	for fh in front_hubs:
		fh.rotation.y = clamp(-float(c.get("steer", render_yaw)) * 0.58, -0.58, 0.58)
	for i in range(min(hubs.size(), layout.size())):
		var w = layout[i]
		var rest = Vector3(w[0], w[1], w[2])
		var center = target + orientation.xform(rest)
		var axle = orientation.xform(hubs[i].transform.basis.x)
		var contact = center + (axle * axle.y - Vector3.UP).normalized() * w[3]
		var surface = track.surface_at_position(render_s, contact)
		var correction = surface + 0.015 - contact.y
		hubs[i].translation = rest + vertical * (correction if not air else max(-0.13, correction))
		wheel_spins[i] = fmod(wheel_spins[i] - c.v * dt / max(0.1, w[3]), TAU)
		wheels[i].rotation.x = wheel_spins[i]
	spin = wheel_spins[0] if not wheel_spins.empty() else 0.0
	for i in range(boost_aura.size()):
		var aura = boost_aura[i]
		aura.visible = abs(c.v) > 2.5 and boosting
		var amount = 1.30 + i * 0.27
		aura.scale = Vector3(amount, amount, 1.0)
	for fm in boost_flames:
		fm.visible = boosting
		if boosting:
			fm.scale = Vector3(1.0, 0.85 + 0.35 * sin(spin * 7.0), 1.0)
	last_rescue = c.rescues
	last_s = c.s
	new_pose = false

# Render-only view of the authoritative rigid body. No chassis lift, rail clamp or track projection.
func physical_pose(track,c,dt,physics=null):
	var target=Vector3(c.wx,c.y,c.wz)
	var heading=track.heading(c.s)-c.yaw
	translation=target
	rotation=Vector3(c.pitch,heading,c.roll)
	# Shared interpolated race snapshot is used for the chassis. Wheel compression is cosmetic.
	var layout=hub_layout if not hub_layout.empty() else Catalog.WHEEL_LAYOUTS[kind]
	var indices=[]
	if physics!=null and is_instance_valid(physics): indices=physics.get_meta("visual_indices")
	while wheel_spins.size()<wheels.size(): wheel_spins.append(0.0)
	for i in range(min(hubs.size(),layout.size())):
		var w=layout[i]
		var rest=Vector3(w[0],w[1],w[2])
		var ray_index=indices.find(i)
		var steer_angle=-float(c.get("steer",0.0))*0.55 if w[2]<0 else 0.0
		var angular_speed=c.v/max(0.1,w[3])
		if ray_index>=0 and physics!=null and ray_index<physics.wheel_array.size():
			var ray=physics.wheel_array[ray_index]
			var center_y=ray.translation.y-ray.spring_current_length+physics.visual_origin_offset
			if ray.vehicle.is_ready and physics.mode==RigidBody.MODE_RIGID: rest.y=center_y
			steer_angle=ray.rotation.y
			angular_speed=ray.spin
		hubs[i].translation=rest
		hubs[i].rotation.y=steer_angle
		wheel_spins[i]=fmod(wheel_spins[i]-angular_speed*dt,TAU)
		wheels[i].rotation.x=wheel_spins[i]
	if ground_shadow!=null:
		ground_shadow.visible=c.grounded
		ground_shadow.translation.y=c.contact_y+0.045-target.y
	var boosting=c.boost_left>0.0
	for i in range(boost_aura.size()):
		boost_aura[i].visible=boosting and abs(c.v)>2.5
		boost_aura[i].scale=Vector3(1.30+i*0.27,1.30+i*0.27,1.0)
	for fm in boost_flames: fm.visible=boosting
	last_s=c.s
	last_rescue=c.rescues
	new_pose=false

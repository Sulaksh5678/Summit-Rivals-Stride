extends Reference
const Catalog = preload("res://scripts/catalog.gd")

var tool = SurfaceTool.new()
var count = 0

func _init(material = null):
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if material != null: tool.set_material(material)

func vertex(p, n, color, uv = Vector2()):
	tool.add_normal(n)
	tool.add_color(color)
	tool.add_uv(uv)
	tool.add_vertex(p)
	count += 1

func tri(a, b, c, color, outward, ua = Vector2(), ub = Vector2(1, 0), uc = Vector2(1, 1)):
	var n = (b - a).cross(c - a)
	if n.length_squared() < 1e-10: return
	n = n.normalized()
	if n.dot(outward) >= 0:
		vertex(a, n, color, ua)
		vertex(c, n, color, uc)
		vertex(b, n, color, ub)
	else:
		n = - n
		vertex(a, n, color, ua)
		vertex(b, n, color, ub)
		vertex(c, n, color, uc)

func quad(a, b, c, d, color, outward):
	tri(a, b, c, color, outward, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	tri(a, c, d, color, outward, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1))

func box(center, size, color, basis = Basis()):
	var pts = []
	for x in [- 1, 1]:
		for y in [- 1, 1]:
			for z in [- 1, 1]:
				pts.append(center + basis.xform(Vector3(x * size.x, y * size.y, z * size.z) * 0.5))
	for f in [[0, 1, 3, 2, Vector3.LEFT], [4, 6, 7, 5, Vector3.RIGHT], [0, 4, 5, 1, Vector3.DOWN], [2, 3, 7, 6, Vector3.UP], [0, 2, 6, 4, Vector3.FORWARD], [1, 5, 7, 3, Vector3.BACK]]:
		quad(pts[f[0]], pts[f[1]], pts[f[2]], pts[f[3]], color, basis.xform(f[4]))

func tube(a, b, r, color, segments = 7, end_ratio = 1.0):
	var delta = b - a
	if delta.length_squared() < 1e-8: return
	var axis = delta.normalized()
	var tangent = axis.cross(Vector3.UP)
	if tangent.length_squared() < 0.001: tangent = axis.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var side = axis.cross(tangent).normalized()
	for i in range(segments):
		var t = TAU * i / segments
		var t2 = TAU * (i + 1) / segments
		var p = tangent * cos(t) + side * sin(t)
		var q = tangent * cos(t2) + side * sin(t2)
		quad(a + p * r, b + p * r * end_ratio, b + q * r * end_ratio, a + q * r, color, p + q)
		if end_ratio > 0.02:
			tri(b, b + p * r * end_ratio, b + q * r * end_ratio, color, axis)
		tri(a, a + q * r, a + p * r, color, - axis)

func cone(base_center, height, r, color, segments = 7, tip_offset = Vector3.ZERO):
	var tip = base_center + Vector3.UP * height + tip_offset
	for i in range(segments):
		var t = TAU * i / segments
		var t2 = TAU * (i + 1) / segments
		var a = base_center + Vector3(cos(t) * r, 0, sin(t) * r)
		var b = base_center + Vector3(cos(t2) * r, 0, sin(t2) * r)
		var mid = (a + b) * 0.5 - base_center + Vector3.UP * (r * 0.45)
		tri(tip, b, a, color, mid)
		tri(base_center, a, b, color.darkened(0.28), Vector3.DOWN)

func ellipsoid(o, r, color, segments = 14, bands = 7):
	for y in range(bands):
		var v = - PI / 2.0 + PI * y / bands
		var v2 = - PI / 2.0 + PI * (y + 1) / bands
		for j in range(segments):
			var t = TAU * j / segments
			var t2 = TAU * (j + 1) / segments
			var a = Vector3(cos(t) * cos(v), sin(v), sin(t) * cos(v))
			var b = Vector3(cos(t2) * cos(v), sin(v), sin(t2) * cos(v))
			var c = Vector3(cos(t2) * cos(v2), sin(v2), sin(t2) * cos(v2))
			var d = Vector3(cos(t) * cos(v2), sin(v2), sin(t) * cos(v2))
			quad(o + a * r, o + b * r, o + c * r, o + d * r, color, a + b + c + d)

func finish(node):
	if count == 0: return null
	var m = MeshInstance.new()
	m.mesh = tool.commit()
	node.add_child(m)
	return m

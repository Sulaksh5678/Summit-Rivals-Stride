extends Reference
const Catalog = preload("res://scripts/catalog.gd")
var id = 0
var data
var length_m = 0.0
var loop_length = 0.0
var width = 6.0
var seed_f = 0.0
var shoulder_width = 5.0
var road_offsets = []
var terrain_offsets = []
var drive_offsets = []
var mesh_rows = {}
var imported = false
var route = []
var corner_limits = []

func _init(index = 0):
	id = int(clamp(index, 0, Catalog.MAPS.size() - 1))
	data = Catalog.MAPS[id]
	length_m = float(data[2])
	width = data[3]
	imported = id >= 10
	loop_length = length_m - 22.0 if id in [8,9] else 0.0
	if imported:
		var f = File.new()
		if f.open("res://assets/maps/" + str(id) + "/route.json", File.READ) == OK:
			var parsed = JSON.parse(f.get_as_text())
			f.close()
			if parsed.error == OK:
				for p in parsed.result:
					route.append(Vector3(p[0],p[1],p[2]))
		if route.size() < 2:
			imported = false
	seed_f = data[7] * 0.113
	road_offsets = [-width, -width * 0.5, 0.0, width * 0.5, width]
	drive_offsets = []
	for i in range(6, 0, -1): drive_offsets.append(-width - float(i))
	drive_offsets += road_offsets
	for i in range(1, 7): drive_offsets.append(width + float(i))
	# Keep adjacent terrain strips inside the curvature radius.
	terrain_offsets = [-56.0, -38.0, -24.0, -18.0] + drive_offsets + [18.0, 24.0, 38.0, 56.0]
	if imported:
		drive_offsets = [-width-1.0] + road_offsets + [width+1.0]
		terrain_offsets = drive_offsets.duplicate()
		prepare_corner_limits()

# C1 continuous interpolation, preserving every original mesh-row vertex.
func route_pos(s):
	var last = route.size()-1
	if s <= 0.0: return route[0]+(route[1]-route[0])*(s*0.5)
	if s >= last*2.0: return route[last]+(route[last]-route[last-1])*((s-last*2.0)*0.5)
	var i = int(floor(s*0.5))
	var t = s*0.5-i
	var p0 = route[max(0,i-1)]
	var p1 = route[i]
	var p2 = route[i+1]
	var p3 = route[min(last,i+2)]
	if i == 0: p0 = p1*2.0-p2
	if i+1 == last: p3 = p2*2.0-p1
	var m1 = (p2-p0)*0.5
	var m2 = (p3-p1)*0.5
	var t2 = t*t
	var t3 = t2*t
	return p1*(2.0*t3-3.0*t2+1.0)+m1*(t3-2.0*t2+t)+p2*(-2.0*t3+3.0*t2)+m2*(t3-t2)

# Speed envelope computed once, not every physics tick. No heading assistance.
func prepare_corner_limits():
	var count = int(ceil(length_m/4.0))+3
	for i in range(count):
		var s = i*4.0
		var curvature = abs(wrapf(heading(s+3.0)-heading(s-3.0),-PI,PI))/(6.0*metric(s))
		corner_limits.append(min(100.0,sqrt(15.0/max(0.001,curvature))))
	for i in range(count-2,-1,-1):
		var next = corner_limits[i+1]
		corner_limits[i] = min(corner_limits[i],sqrt(next*next+2.0*9.0*4.0*metric(i*4.0)))

func corner_speed(s,grip):
	if corner_limits.empty(): return 100.0
	var p = clamp(s*0.25,0.0,float(corner_limits.size()-2))
	var i = int(floor(p))
	return min(100.0,lerp(corner_limits[i],corner_limits[i+1],p-i)*sqrt(clamp(grip,0.7,1.3)))

func route_tangent(s):
	var t = route_pos(s + 2.0) - route_pos(s - 2.0)
	t.y = 0.0
	return t.normalized()

func loop_center(s):
	var a = TAU * s / loop_length
	if id == 8:
		return Vector3(234.0 * sin(a), 0.0, -250.0 * cos(a) - 13.0 * cos(3.0 * a))
	return Vector3(222.0 * sin(a) + 12.0 * sin(2.0 * a), 0.0, -210.0 * cos(a) - 8.0 * cos(3.0 * a))

func loop_tangent(s):
	var a = TAU * s / loop_length
	var rate = TAU / loop_length
	if id == 8:
		return Vector3(234.0 * cos(a), 0.0, 250.0 * sin(a) + 39.0 * sin(3.0 * a)) * rate
	return Vector3(222.0 * cos(a) + 24.0 * cos(2.0 * a), 0.0, 210.0 * sin(a) + 24.0 * sin(3.0 * a)) * rate

func plan_point(s, lane):
	var middle = route_pos(s) if imported else (loop_center(s) if loop_length > 0.0 else Vector3(center(s), 0.0, -s))
	middle.y = 0.0
	return middle + horizontal(s) * lane

func center(s):
	var span = float(data[6])
	return 0.27 * span * sin(s / span + seed_f) + 0.09 * span * sin(s / (span * 0.55) + seed_f * 2.3) + 5.0 * sin(s / 72.0 + seed_f)

func derivative(s):
	var span = float(data[6])
	return 0.27 * cos(s / span + seed_f) + (0.09 / 0.55) * cos(s / (span * 0.55) + seed_f * 2.3) + (5.0 / 72.0) * cos(s / 72.0 + seed_f)

func raw_elevation(s):
	if imported: return route_pos(s).y
	if loop_length > 0.0:
		var a = TAU * s / loop_length
		return (5.0 if id == 8 else 8.0) * sin(a) + 2.0 * cos(3.0 * a)
	var t = s + seed_f * 28.0
	var hills = 4.5 * sin(t / 100.0) + 1.6 * sin(t / 48.0) + 0.55 * sin(t / 19.3)
	return s * data[5] + hills


func crossings():
	return [] # V17: no moving obstructions across the racing surface

func crossing_phase(t, crossing):
	return fposmod(max(0.0, t) + 5.0 + crossing / 96.0, 42.0)

func crossing_closed(t, crossing):
	return crossing_phase(t, crossing) < 19.0

func elevation(s):
	var h = raw_elevation(s)
	for crossing in crossings():
		if abs(s - crossing) < 28.0:
			return lerp(raw_elevation(crossing), h, smoothstep(10.0, 28.0, abs(s - crossing)))
	return h

func bank(s):
	if imported: return 0.0
	if loop_length > 0.0:
		return 0.055 + 0.022 * cos(TAU * s / loop_length * 2.0)
	var b = 0.035 * sin(s / 71.0 + seed_f) + 0.012 * sin(s / 24.0)
	for crossing in crossings():
		if abs(s - crossing) < 24.0: return b * smoothstep(10.0, 24.0, abs(s - crossing))
	return b

func surface(s, lane):
	return elevation(s) + bank(s) * lane

func ground(s, lane):
	if imported: return route_pos(s).y - max(0.0, abs(lane) - width) * 0.03
	var d = max(0.0, abs(lane) - width)
	var v = surface(s, clamp(lane, - width, width))
	if d == 0.0: return v
	if d <= 6.0: return v - d * 0.025
	if loop_length > 0.0:
		return v - min(d, 12.0) * 0.025 + smoothstep(12.0, 70.0, d) * (2.0 + 2.0 * sin(TAU * s / loop_length * 3.0 + lane * 0.07))
	var near = (0.35 * sin(s * 0.09 + lane * 0.24) + 0.55 * sin(s * 0.031 + lane * 0.16 + seed_f)) * min(d / 6.0, 1.0)
	var influence = clamp( (d - 3.0) / 90.0, 0.0, 1.0)
	var side = sign(lane)
	var mass = (0.49 + 0.27 * sin(s / 99.0 + lane / 57.0 + seed_f) + 0.19 * sin(s / 41.0 - lane / 28.0) + 0.1 * cos(s / 19.0 + lane / 16.0))
	var ridge = (d * 0.35 + 13.0) * mass * influence
	if id == 3 and side < 0: ridge = - min(55.0, d * 0.51) * influence
	elif id == 4: ridge *= 0.34
	elif id == 2 or id == 5: ridge *= 1.62
	elif id == 1: ridge *= 1.35
	var natural = v + near + ridge + sin(d * 0.23 + s * 0.11) * min(d * 0.11, 0.9) * influence
	# Graded shoulder: smooth extension of the asphalt, no terrain ridge or ditch inside guardrails.
	var shoulder = v - d * 0.025
	return lerp(shoulder, natural, smoothstep(6.0, 12.0, d))

func point(s, lane = 0.0, terrain = false):
	var p = plan_point(s, lane)
	p.y = ground(s, lane) if terrain else surface(s, lane)
	return p

func forward(s):
	return (point(s + 0.65) - point(s - 0.65)).normalized()

func horizontal(s):
	if imported:
		var tangent = route_tangent(s)
		return Vector3(-tangent.z, 0.0, tangent.x)
	if loop_length > 0.0:
		var tangent = loop_tangent(s)
		return Vector3(-tangent.z, 0.0, tangent.x).normalized()
	var dx = derivative(s)
	return Vector3(1.0, 0.0, dx).normalized()

func heading(s):
	if imported:
		var tangent = route_tangent(s)
		return atan2(-tangent.x, -tangent.z)
	if loop_length > 0.0:
		var t = loop_tangent(s)
		return atan2(-t.x, -t.z)
	return - atan(derivative(s))

func metric(s):
	if imported:
		var d = route_pos(s+0.5)-route_pos(s-0.5)
		d.y = 0.0
		return max(0.65,d.length())
	if loop_length > 0.0: return loop_tangent(s).length()
	var tangent = derivative(s)
	return sqrt(1.0 + tangent * tangent)

func grid_s(slot):
	return 14.0 - float(int(slot / 2)) * 10.5

func grid_lane(slot):
	return - 1.85 if int(slot) % 2 == 0 else 1.85

func supply_lane(n):
	return[- 1.9, 1.9, 0.0][int(n) % 3]

func gate_count():
	return int(floor( (length_m - 5.0) / 240.0))



# Shared mesh vertex heights, including the shoulder seam. Both render and physics use these.
func mesh_height(s, lane, road):
	var h = ground(s, lane)
	if road: return h + 0.062
	if abs(lane) < width: return h - 0.24
	return h + 0.062 * (1.0 - smoothstep(6.0, 8.0, abs(lane) - width))

func mesh_point(s, lane, road):
	var p = plan_point(s, lane)
	p.y = mesh_height(s, lane, road)
	return p

func drive_row(s):
	var key = int(s)
	if mesh_rows.has(key): return mesh_rows[key]
	if mesh_rows.size() >= 4096: mesh_rows.clear()
	var row = []
	for l in drive_offsets:
		row.append(mesh_point(s, l, abs(l) <= width))
	mesh_rows[key] = row
	return row

# Interpolate in world X/Z rather than the curved road's parameter space.
# Same two triangles, same vertex positions and diagonal as World.sheet().
func tri_height(p, a, b, c):
	var ab = Vector2(b.x - a.x, b.z - a.z)
	var ac = Vector2(c.x - a.x, c.z - a.z)
	var ap = Vector2(p.x - a.x, p.z - a.z)
	var det = ab.cross(ac)
	if abs(det) < 0.000001: return null
	var u = ap.cross(ac) / det
	var v = ab.cross(ap) / det
	if u < -0.0001 or v < -0.0001 or u + v > 1.0001: return null
	return a.y + u * (b.y - a.y) + v * (c.y - a.y)

func drive_surface(s, lane):
	return mesh_surface_at(s, lane, plan_point(s, lane))

func surface_at_position(near_s, position):
	var coordinates = road_coords(near_s, position)
	return mesh_surface_at(coordinates.x, coordinates.y, position)

func mesh_surface_at(s, lane, p):
	var a = floor(s / 2.0) * 2.0
	var l = clamp(lane, drive_offsets[0], drive_offsets[drive_offsets.size() - 1])
	var j = 0
	while j < drive_offsets.size() - 2 and l > drive_offsets[j + 1]: j += 1
	# Curvature may move a point just across a tessellated cell edge.
	for row_offset in [0, -2, 2]:
		var r0 = drive_row(a + row_offset)
		var r1 = drive_row(a + row_offset + 2.0)
		for col_offset in [0, -1, 1]:
			var k = j + col_offset
			if k < 0 or k >= drive_offsets.size() - 1: continue
			var h = tri_height(p, r0[k], r1[k], r0[k + 1])
			if h != null: return h
			h = tri_height(p, r0[k + 1], r1[k], r1[k + 1])
			if h != null: return h
	return ground(s, l) + 0.062

# A conservative bounding circle covers the entire car even while yawed or airborne.
func lane_limit(kind, yaw = 0.0):
	var bounds = Catalog.BODY_BOUNDS[kind]
	# Oriented footprint, not an always-maximal diagonal. Match visible rail.
	var extent = abs(cos(yaw))*bounds[0]+abs(sin(yaw))*bounds[1]
	var rail_inside = width + (0.015 if imported else 0.07)
	return max(0.5,rail_inside-extent-0.04)

# Convert a world position to nearby track coordinates, including road curvature.
func route_grid_point(i):
	var last = route.size()-1
	if i<0: return route[0]+(route[1]-route[0])*float(i)
	if i>last: return route[last]+(route[last]-route[last-1])*float(i-last)
	return route[i]

func road_coords(s, pos):
	if imported:
		var best_s = s
		var best = INF
		var target = Vector2(pos.x,pos.z)
		var center_i = int(floor(s/2.0))
		var start = route_grid_point(center_i-5)
		var a = Vector2(start.x,start.z)
		for i in range(center_i-5,center_i+6):
			var b3 = route_grid_point(i+1)
			var b = Vector2(b3.x,b3.z)
			var delta = b-a
			var t = clamp((target-a).dot(delta)/max(0.00001,delta.length_squared()),0.0,1.0)
			var distance = target.distance_squared_to(a+delta*t)
			if distance < best:
				best = distance
				best_s = (i+t)*2.0
			a = b
		return Vector2(best_s,(pos-plan_point(best_s,0.0)).dot(horizontal(best_s)))
	var q = s
	for i in range(3):
		var tangent = loop_tangent(q) if loop_length > 0.0 else Vector3(derivative(q), 0.0, -1.0)
		var step = (pos - plan_point(q, 0.0)).dot(tangent) / tangent.length_squared()
		q += step
		if abs(step) < 0.002: break
	var lane = (pos - plan_point(q, 0.0)).dot(horizontal(q))
	return Vector2(q, lane)

# Invert the same position mapping used by rendering. Refine the closest
# centreline projection so a world-space move does not drift on a bend.
func motion_coords(s, position):
	# Start at the previous section, not the nearest unrelated hairpin branch.
	var origin = plan_point(s,0.0)
	var lane = (position-origin).dot(horizontal(s))
	var q = Vector2(s,lane)
	var movement = position-plan_point(s,lane)
	var longitudinal = abs(movement.dot(Vector3(-sin(heading(s)),0.0,-cos(heading(s)))))
	# Local trust region, also allows small contact-separation corrections.
	var reach = clamp(longitudinal/max(metric(s),0.65)*3.5+1.2,1.2,12.0)
	for iteration in range(6):
		var p = plan_point(q.x,q.y)
		var residual = Vector2(position.x-p.x,position.z-p.z)
		if residual.length_squared() < 0.0000001: break
		var along = (plan_point(q.x+0.10,q.y)-plan_point(q.x-0.10,q.y))/0.2
		var across = horizontal(q.x)
		var a = Vector2(along.x,along.z)
		var b = Vector2(across.x,across.z)
		var det = a.cross(b)
		if abs(det) < 0.08: break
		var step = clamp(residual.cross(b)/det,-2.0,2.0)
		q.x = clamp(q.x+step,s-reach,s+reach)
		q.y = (position-plan_point(q.x,0.0)).dot(horizontal(q.x))
	return q

# A least-squares support plane through the actual tire contact points.
func support_pose(s, lane, yaw, kind):
	var layout = Catalog.WHEEL_LAYOUTS[kind]
	var origin = point(s, lane)
	var flat = Basis(Vector3.UP, heading(s) - yaw)
	var mx = 0.0
	var mz = 0.0
	var mh = 0.0
	var samples = []
	for w in layout:
		var p = origin + flat.xform(Vector3(w[0], 0.0, w[2]))
		var q = road_coords(s, p)
		var h = mesh_surface_at(q.x, q.y, p) - (w[1] - w[3])
		samples.append(h)
		mx += w[0]
		mz += w[2]
		mh += h
	var n = float(layout.size())
	mx /= n
	mz /= n
	mh /= n
	var xx = 0.0
	var zz = 0.0
	var xz = 0.0
	var xh = 0.0
	var zh = 0.0
	for i in range(layout.size()):
		var x = layout[i][0] - mx
		var z = layout[i][2] - mz
		var h = samples[i] - mh
		xx += x*x
		zz += z*z
		xz += x*z
		xh += x*h
		zh += z*h
	var det = max(0.0001, xx*zz - xz*xz)
	var sx = (xh*zz - zh*xz) / det
	var sz = (zh*xx - xh*xz) / det
	var base = mh - sx*mx - sz*mz
	# Avoid burying the chassis on a non-planar patch. Suspension absorbs small residuals.
	for i in range(layout.size()):
		base = max(base, samples[i] - sx * layout[i][0] - sz * layout[i][2] - 0.10)
	base = max(base, drive_surface(s, lane) - 0.04)
	return Vector3(base, atan(-sz), atan(sx))

# One tessellation for the rendered road and the drivable collision mesh.
const CELL_INDICES = [0,2,1,1,2,3]

func rail_faces(s, side):
	var lane = side * (width + (0.10 if imported else 0.19))
	var a = mesh_point(s, lane, false)
	var b = mesh_point(s + 2, lane, false)
	var lift = Vector3.UP * (0.86 if imported else 1.10)
	if side < 0:
		return [b,a,b+lift,b+lift,a,a+lift]
	return [a,b,a+lift,a+lift,b,b+lift]

func drive_start():
	return -8 if imported else -192

func drive_end():
	return int(ceil((length_m+8.0)/2.0))*2 if imported else int(ceil((length_m+192.0)/2.0))*2

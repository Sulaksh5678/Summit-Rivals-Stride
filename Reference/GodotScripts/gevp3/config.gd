extends Reference
const Catalog=preload("res://scripts/catalog.gd")
const Controller=preload("res://scripts/gevp3/vehicle.gd")
const WheelController=preload("res://scripts/gevp3/wheel.gd")
# Approximate category masses; wheel centers and radii come from the selected visual model.
const MASSES=[1995,1420,746,1715,540,1695,1772,1570,1450,1560,1740,1850,1490,1950,1280,1270,1510,1650,1520,1740]
func make(parent,visual,c,track):
	var k=c.type
	var stats=Catalog.CARS[k]
	var bounds=Catalog.BODY_BOUNDS[k]
	var car=Controller.new()
	car.name="PhysicsCar_%d"%c.id
	car.collision_layer=2
	# Suspension rays own road contact. The hull still collides with cars and rails.
	car.collision_mask=2|4
	car.continuous_cd=false
	car.can_sleep=false
	car.contacts_reported=8
	car.mode=RigidBody.MODE_STATIC
	car.linear_damp=0.025
	car.angular_damp=0.35
	var pm=PhysicsMaterial.new()
	pm.friction=0.055
	pm.bounce=0.0
	car.physics_material_override=pm
	car.vehicle_mass=MASSES[k]
	car.mass=car.vehicle_mass
	car.steering_speed=8.0
	car.countersteer_speed=12.0
	car.countersteer_assist=0.52
	car.front_damping_ratio=0.84
	car.rear_damping_ratio=0.84
	car.front_spring_length=0.32 if k in [9,10,11,19] else 0.28
	car.rear_spring_length=car.front_spring_length
	car.front_resting_ratio=0.55
	car.rear_resting_ratio=0.55
	car.front_bump_damp_multiplier=1.05
	car.rear_bump_damp_multiplier=1.05
	car.front_rebound_damp_multiplier=1.25
	car.rear_rebound_damp_multiplier=1.25
	car.front_arb_ratio=0.20
	car.rear_arb_ratio=0.17
	car.front_camber=0.0
	car.rear_camber=0.0
	car.front_toe=0.0
	car.rear_toe=0.0
	car.front_torque_split=0.42 if k in [0,3,6,7,11,13,17,19] else 0.24
	car.variable_torque_split=false
	car.rear_locking_differential_engage_torque=-1.0
	car.front_locking_differential_engage_torque=-1.0
	car.stability_yaw_strength=3.2
	car.stability_yaw_ground_multiplier=2.2
	car.stability_upright_spring=2.8
	car.stability_upright_damping=car.vehicle_mass*0.65
	car.braking_grip_multiplier=1.5
	car.coefficient_of_friction={"Road":clamp(1.35*stats[4]*track.data[4],1.15,1.78),"Dirt":0.95,"Grass":0.75}
	car.tire_stiffnesses={"Road":5.0,"Dirt":0.65,"Grass":0.50}
	car.longitudinal_grip_ratio={"Road":0.95,"Dirt":0.66,"Grass":0.60}
	car.front_abs_spin_difference_threshold=8.0
	car.rear_abs_spin_difference_threshold=8.0
	car.traction_control_max_slip=1.5
	car.max_torque=car.vehicle_mass*stats[2]*0.045
	car.launch_accel=clamp(stats[2]*0.58,7.0,10.0)
	car.visual_origin_offset=0.32 if k in [2,4] else 0.43
	car.motor_moment=0.65
	car.shift_time=0.18
	car.clutch_out_rpm=1900.0
	car.max_rpm=7800.0 if k in [2,4] else 7100.0
	car.idle_rpm=900.0
	car.motor_rpm=car.idle_rpm
	car.torque_curve=Curve.new()
	car.torque_curve.add_point(Vector2(0.0,0.48))
	car.torque_curve.add_point(Vector2(0.25,0.83))
	car.torque_curve.add_point(Vector2(0.62,1.0))
	car.torque_curve.add_point(Vector2(1.0,0.70))
	var layout=visual.hub_layout if not visual.hub_layout.empty() else Catalog.WHEEL_LAYOUTS[k]
	var ordered=[]
	for front in [true,false]:
		for side in [-1,1]:
			var best=-1
			var best_score=INF
			for i in range(layout.size()):
				var w=layout[i]
				if (w[2]<0.0)!=front or sign(w[0])!=side: continue
				if abs(w[2])<best_score:
					best=i
					best_score=abs(w[2])
			ordered.append(best)
	# Catalog is a validated fallback for an incomplete visual layout.
	if ordered.has(-1):
		layout=Catalog.WHEEL_LAYOUTS[k]
		ordered=[0,1,2,3]
	var refs=[]
	var wb=0.5*(layout[ordered[2]][2]+layout[ordered[3]][2]-layout[ordered[0]][2]-layout[ordered[1]][2])
	car.max_steering_angle=deg2rad(clamp(38.0+(wb-2.7)*2.0,35.0,42.0))
	car.front_weight_distribution=0.46 if k in [0,1,2,3,4,6,7,12,13,14,15] else 0.53
	var fr=0.5*(layout[ordered[0]][3]+layout[ordered[1]][3])
	var rr=0.5*(layout[ordered[2]][3]+layout[ordered[3]][3])
	car.front_tire_radius=fr
	car.rear_tire_radius=rr
	car.final_drive=car.max_rpm*TAU/60.0*rr/(stats[3]*0.8)
	car.front_tire_width=245.0 if !(k in [2,4])  else 300.0
	car.rear_tire_width=275.0 if !(k in [2,4])  else 340.0
	for j in range(4):
		var w=layout[ordered[j]]
		var ray=WheelController.new()
		ray.name="Suspension_%d"%j
		ray.enabled=true
		ray.measured_radius=w[3]
		ray.collision_mask=1
		ray.exclude_parent=true
		var travel=car.front_spring_length if j<2 else car.rear_spring_length
		ray.translation=Vector3(w[0],w[1]+travel*0.45-car.visual_origin_offset,w[2])
		car.add_child(ray)
		refs.append(ray)
	car.front_left_wheel=refs[0]
	car.front_right_wheel=refs[1]
	car.rear_left_wheel=refs[2]
	car.rear_right_wheel=refs[3]
	# Bevelled convex hull, not visual triangle mesh. Low belly, narrower nose/tail.
	var hull=ConvexPolygonShape.new()
	var pts=PoolVector3Array()
	var bottom=0.21
	var top=0.76 if k in [2,4] else 1.02
	for y in [bottom,top]:
		var width=bounds[0]*0.95
		var length=bounds[1]*0.96
		for corner in [[-0.72,-1], [0.72,-1],[1,-0.72],[1,0.72],[0.72,1],[-0.72,1],[-1,0.72],[-1,-0.72]]:
			pts.append(Vector3(corner[0]*width,y-car.visual_origin_offset,corner[1]*length))
	hull.points=pts
	var collider=CollisionShape.new()
	collider.shape=hull
	car.add_child(collider)
	car.wheelbase_m=wb
	car.vehicle_inertia=Vector3(car.vehicle_mass*wb*wb/12.0,car.vehicle_mass*(wb*wb+4.0*bounds[0]*bounds[0])/12.0,car.vehicle_mass*bounds[0]*bounds[0]/3.0)
	var pos=track.plan_point(c.s,c.lane)
	pos.x=c.get("wx",pos.x)
	pos.z=c.get("wz",pos.z)
	pos.y=c.y+0.04
	car.rotation=Vector3(c.pitch,track.heading(c.s)-c.yaw,c.roll)
	car.translation=pos+car.transform.basis.y*car.visual_origin_offset
	parent.add_child(car)
	# Maintain the exact original visual and material setup as a separate child of scenery.
	car.set_meta("visual_indices",ordered)
	car.set_meta("top_speed",stats[3])
	return car

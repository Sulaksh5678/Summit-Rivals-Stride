# Portions are Copyright (c) 2021 Dechode
# https://github.com/Dechode/Godot-Advanced-Vehicle

# Portions are Copyright (c) 2024 Baron Wittman
# https://lupine-vidya.itch.io/gdsim/devlog/677572/series-driving-simulator-workshop-mirror

extends RayCast

## The [Node3D] correlating to this Wheel, which will have its
## rotation manipulated to make it spin and rotate.
## [br][br]
## [b]Tip:[/b] Make sure that your wheel is facing in the [b]+Z[/b] axis
## as this is considered the forward direction by both Godot and this script.
## [br][br]
## [b]Tip:[/b] If you're having issues with positioning your wheel,
## try parenting it to a [Node3D] and using that as the wheel node instead.
var wheel_node

var wheel_mass = 15.0
var measured_radius = 0.0
var tire_radius = 0.3
var tire_width = 205.0
var ackermann = 0.15
var contact_patch = 0.2
var braking_grip_multiplier = 1.4
var surface_type = ""
var tire_stiffnesses = { "Road" : 5.0, "Dirt" : 0.5, "Grass" : 0.5 }
var coefficient_of_friction = { "Road" : 2.0, "Dirt" : 1.4, "Grass" : 1.0 }
var rolling_resistance = { "Road" : 1.0, "Dirt" : 2.0, "Grass" : 4.0 }
var lateral_grip_assist = { "Road" : 0.05, "Dirt" : 0.0, "Grass" : 0.0}
var longitudinal_grip_ratio = { "Road" : 0.5, "Dirt": 0.5, "Grass" : 0.5}

var spring_length = 0.15
var spring_rate = 0.0
var slow_bump = 0.0
var fast_bump = 0.0
var slow_rebound = 0.0
var fast_rebound = 0.0
var fast_damp_threshold = 127.0
var antiroll = 0.0
var toe = 0.0
var bump_stop_multiplier = 1.0
var wheel_to_body_torque_multiplier = 0.0
var mass_over_wheel = 0.0

var wheel_moment = 0.0
var spin = 0.0
var spin_velocity_diff = 0.0
var spring_force = 0.0
var applied_torque = 0.0
var local_velocity = Vector3.ZERO
var previous_velocity = Vector3.ZERO
var previous_global_position = Vector3.ZERO
var force_vector = Vector2.ZERO
var slip_vector = Vector2.ZERO
var previous_compression = 0.0
var spring_current_length = 0.0
var max_spring_length = 0.0
var antiroll_force = 0.0
var damping_force = 0.0
var steering_ratio = 0.0
var last_collider
var last_collision_point = Vector3.ZERO
var last_collision_normal = Vector3.ZERO
var current_cof = 0.0
var current_rolling_resistance = 0.0
var current_lateral_grip_assist = 0.0
var current_longitudinal_grip_ratio = 0.0
var current_tire_stiffness = 0.0
var abs_enable_time = 0.0
var abs_pulse_time = 0.3
var abs_spin_difference_threshold = -12.0
var limit_spin = false
var is_driven = false
var opposite_wheel
var beam_axle = 0.0

var vehicle

func initialize() -> void:
	if measured_radius>0.0: tire_radius=measured_radius
	wheel_moment = 0.5 * wheel_mass * pow(tire_radius, 2)
	set_cast_to(Vector3.DOWN * (spring_length + tire_radius))
	vehicle = get_parent()
	previous_global_position = global_transform.origin
	add_exception(vehicle)
	max_spring_length = spring_length
	current_cof = coefficient_of_friction[surface_type]
	current_rolling_resistance = rolling_resistance[surface_type]
	current_lateral_grip_assist = lateral_grip_assist[surface_type]
	current_longitudinal_grip_ratio = longitudinal_grip_ratio[surface_type]
	current_tire_stiffness = 1000000.0 + 8000000.0 * tire_stiffnesses[surface_type]

func steer(input : float, max_steering_angle : float):
	input *= steering_ratio
	rotation.y = (max_steering_angle * (input + (1 - cos(input * 0.5 * PI)) * ackermann)) + toe

func process_torque(drive : float, drive_inertia : float, brake_torque : float, allow_abs : bool, delta : float) -> float:
	## Add the torque the wheel produced last frame from surface friction
	var net_torque = force_vector.y * tire_radius
	var previous_spin = spin
	net_torque += drive
	
	## If antilock brakes are still active, don't apply brake torque
	if abs_enable_time > vehicle.delta_time:
		brake_torque = 0.0
		allow_abs = false
	
	## If the wheel slip from braking is too great, enable the antilock brakes
	if abs(spin) > 5.0 and spin_velocity_diff < abs_spin_difference_threshold:
		if allow_abs and brake_torque > 0.0:
			brake_torque = 0.0
			abs_enable_time = vehicle.delta_time + abs_pulse_time
	
	## Applied torque is used to ensure the wheels don't apply more force
	## than the motor or brakes applied to the wheel
	if is_zero_approx(spin):
		applied_torque = abs(drive - brake_torque)
	else:
		applied_torque = abs(drive - (brake_torque * sign(spin)))
	
	## If braking and nearly stopped, just stop the wheel completely.
	if abs(spin) < 5.0 and brake_torque > abs(net_torque):
		if allow_abs and abs(local_velocity.z) > 2.0:
			abs_enable_time = vehicle.delta_time + abs_pulse_time
		else:
			spin = 0.0
	else:
		## Spin the wheel based on the provided torque. The tire forces will handle
		## applying that force to the vehicle.
		net_torque -= brake_torque * sign(spin)
		var new_spin : float = spin + ((net_torque / (wheel_moment + drive_inertia)) * delta)
		if sign(spin) != sign(new_spin) and brake_torque > abs(drive):
			new_spin = 0.0
		spin = new_spin
	
	## The returned value is used to track wheel speed difference
	if is_zero_approx(drive * delta):
		return 0.5
	else:
		return (spin - previous_spin) * (wheel_moment + drive_inertia) / (drive * delta)

func process_forces(opposite_compression : float, braking : bool, delta : float) -> float:
	force_raycast_update()
	previous_velocity = local_velocity
	var offset=global_transform.origin-vehicle.global_transform.origin
	local_velocity = global_transform.basis.xform_inv(vehicle.tick_linear + vehicle.tick_angular.cross(offset))
	last_collider=null
	if is_colliding():
		last_collider=get_collider()
		last_collision_point=get_collision_point()
		last_collision_normal=get_collision_normal()
		if last_collision_normal.dot(Vector3.UP)<0.0:
			last_collision_normal=-last_collision_normal
		if last_collision_normal.y<0.35:
			last_collider=null
		if last_collider!=null:
			surface_type="Dirt" if last_collider.is_in_group("Dirt") else "Road"
			current_cof=coefficient_of_friction[surface_type]
			current_rolling_resistance=rolling_resistance[surface_type]
			current_longitudinal_grip_ratio=longitudinal_grip_ratio[surface_type]
	var compression=process_suspension(opposite_compression,delta)
	if last_collider!=null and spring_force>0.0:
		vehicle.active_contacts+=1
		var contact=last_collision_point-vehicle.global_transform.origin
		var normal=last_collision_normal
		var tz=global_transform.basis.z.slide(normal).normalized()
		var tx=normal.cross(tz).normalized()
		var velocity=vehicle.tick_linear+vehicle.tick_angular.cross(contact)
		local_velocity=Vector3(velocity.dot(tx),velocity.dot(normal),velocity.dot(tz))
		process_tires(braking,delta)
		vehicle.pending_contacts.append([contact,normal*spring_force+tx*force_vector.x+tz*force_vector.y])
	else:
		force_vector=Vector2.ZERO
		slip_vector=Vector2.ZERO
		spin=move_toward(spin,0.0,delta*3.0)
		spring_force=0.0
	return compression

func process_suspension(opposite_compression : float, delta : float) -> float:
	if last_collider==null:
		spring_current_length=spring_length
		previous_compression=0.0
		spring_force=0.0
		return 0.0
	var raw_length=last_collision_point.distance_to(global_transform.origin)-tire_radius
	spring_current_length=clamp(raw_length,0.0,spring_length)
	var compression=(spring_length-spring_current_length)*1000.0
	# Contact-point vertical velocity avoids a one-tick artificial spring kick on seams.
	var offset=last_collision_point-vehicle.global_transform.origin
	var velocity=vehicle.tick_linear+vehicle.tick_angular.cross(offset)
	var compression_speed=clamp(-velocity.dot(last_collision_normal)*1000.0,-3500.0,3500.0)
	var damping=slow_bump if compression_speed>=0.0 else slow_rebound
	damping_force=compression_speed*damping
	antiroll_force=clamp(antiroll*(compression-opposite_compression),-mass_over_wheel*3.0,mass_over_wheel*3.0)
	var bump=clamp(-raw_length,0.0,0.08)*spring_rate*1000.0
	spring_force=clamp(compression*spring_rate+damping_force+antiroll_force+bump,0.0,mass_over_wheel*9.81*3.2)
	previous_compression=compression
	max_spring_length=spring_length
	return compression

func process_tires(braking : bool, delta : float):
	# GEVP brush-style saturating tyre forces, adapted to a stable arcade torque request.
	# Godot's forward direction is -Z. Positive wheel spin corresponds to forward travel.
	var forward=-local_velocity.z
	var lateral=local_velocity.x
	var grip=max(0.0,current_cof*spring_force)
	var front=steering_ratio>0.0
	var share=vehicle.front_torque_split if front else 1.0-vehicle.front_torque_split
	var request=vehicle.drive_request*share*0.5
	var braking_force=vehicle.brake_request*(0.60 if front else 0.40)*0.5
	if not front:
		braking_force+=vehicle.handbrake_input*vehicle.mass*4.0
	var max_stop=mass_over_wheel*abs(forward)/max(delta,0.001)
	var resistance=min(max_stop,process_rolling_resistance()+braking_force)
	var fz=-request+sign(forward)*resistance
	var slip_angle=atan2(lateral,max(1.8,abs(forward)))
	var corner_stiffness=grip*(7.0 if surface_type=="Road" else 3.1)
	var fx=-clamp(slip_angle*corner_stiffness,-grip,grip)
	var lateral_limit=mass_over_wheel*abs(lateral)*12.0
	fx=clamp(fx,-lateral_limit,lateral_limit)
	# Friction ellipse: lateral and longitudinal demand share the same normal load.
	var long_limit=max(1.0,grip*max(0.75,current_longitudinal_grip_ratio))
	var drift_grip=1.0 if front else lerp(1.0,0.48,vehicle.drift_blend)
	fx*=drift_grip
	var lat_limit=max(1.0,grip*drift_grip)
	var demand=Vector2(fx/lat_limit,fz/long_limit)
	if demand.length()>1.0:
		var scale=1.0/demand.length()
		fx*=scale
		fz*=scale
		vehicle.tcs_active=vehicle.tcs_active or abs(request)>abs(fz)
	force_vector=Vector2(fx,fz)
	slip_vector=Vector2(slip_angle,clamp((-fz-request)/long_limit,-1.0,1.0))
	spin=lerp(spin,forward/max(tire_radius,0.1),1.0-exp(-18.0*delta))
	spin_velocity_diff=spin*tire_radius-forward
	limit_spin=demand.length()<=1.0

func process_rolling_resistance() -> float:
	var rolling_resistance_coefficient = 0.005 + (0.5 * (0.01 + (0.0095 * pow(local_velocity.z * 0.036, 2))))
	return rolling_resistance_coefficient * spring_force * current_rolling_resistance

func get_reaction_torque() -> float:
	return force_vector.y * tire_radius

func get_friction(normal_force : float, surface : String) -> float:
	var surface_cof = 1.0
	if coefficient_of_friction.has(surface):
		surface_cof = coefficient_of_friction[surface]
	return surface_cof * normal_force - (normal_force / (tire_width * contact_patch * 0.2))

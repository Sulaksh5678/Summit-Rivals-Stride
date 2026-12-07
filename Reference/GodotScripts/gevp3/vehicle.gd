# Portions are Copyright (c) 2021 Dechode
# https://github.com/Dechode/Godot-Advanced-Vehicle

extends RigidBody

## Assign this to the Wheel [RayCast] that is this vehicle's front left wheel.
var front_left_wheel
## Assign this to the Wheel [RayCast] that is this vehicle's front right wheel.
var front_right_wheel
## Assign this to the Wheel [RayCast] that is this vehicle's rear left wheel.
var rear_left_wheel
## Assign this to the Wheel [RayCast] that is this vehicle's rear right wheel.
var rear_right_wheel

## The rate that the steering input changes in order to smooth
## out direction changes to the wheel.
## Steering input is between -1 and 1. Speed is in units per second.
var steering_speed = 4.25
## The rate that the steering input changes when steering back to center.
## Speed is in units per second.
var countersteer_speed = 11.0
## Reduces steering input based on the vehicle's speed.
## Steering speed is divided by the velocity at this magnitude.
## The larger the number, the slower the steering at speed.
var steering_speed_decay = 0.20
## Further steering input is prevented if the wheels' lateral slip is greater than this number.
var steering_slip_assist = 0.15
## The magnitude to adjust steering toward the direction of travel based on the vehicle's lateral velocity.
var countersteer_assist = 0.9
## Steering input is raised to the power of this number.
## This has the effect of slowing steering input near the limits.
var steering_exponent = 1.5
## The maximum steering angle in radians.
## [br][br]
## [b]Note:[/b] This property is edited in the inspector in degrees. If you want to use degrees in a script, use [code]deg2rad[/code].
var max_steering_angle = deg2rad(40.0)

## The ratio that the wheels turn based on steering input.
## [br]The higher this value, the more the wheels will turn due to steering input.
var front_steering_ratio = 1.0
## Ackermann wheel steering angle correction
#@export var front_ackermann = 0.15
## The ratio the wheels turn based on steering input.
## [br]The higher this value, the more the wheels will turn due to steering input.
var rear_steering_ratio = 0.0


## The rate the throttle input changes to smooth input.
## Throttle input is between 0 and 1. Speed is in units per second.
var throttle_speed = 20.0
## Multiply the throttle speed by this based on steering input.
var throttle_steering_adjust = 0.1
## The rate braking input changes to smooth input.
## Braking input is between 0 and 1. Speed is in units per second.
var braking_speed = 10.0
## Multiplies the automatically calculated brake force.
var brake_force_multiplier = 1.0
## Ratio of total brake force applied as front wheels : back wheels. If this value is
## below 0.0, this value will be automatically calculated instead.
var front_brake_bias = -1.0
## Prevents engine power from causing the tires to slip beyond this value.
## Values below 0 disable the effect.
var traction_control_max_slip = 8.0

## How long the ABS releases the brake, in seconds, when the
## spin threshold is crossed.
var front_abs_pulse_time = 0.03
## The difference in speed required between the wheel and the
## driving surface for ABS to engage.
var front_abs_spin_difference_threshold = 12.0

## How long the ABS releases the brake, in seconds, when the
## spin threshold is crossed.
var rear_abs_pulse_time = 0.03
## The difference in speed required between the wheel and the
## driving surface for ABS to engage.
var rear_abs_spin_difference_threshold = 12.0

## Stability applies torque forces to the vehicle body when the body angle
## relative to the direction of travel exceeds a threshold.
var enable_stability = true
## The yaw angle the vehicle must reach before stability is applied.
## Based on the dot product, 0 being straight, 1 being 90 degrees
var stability_yaw_engage_angle = 0.0
## Strength multiplier for the applied yaw correction.
var stability_yaw_strength = 6.0
## Additional strength multiplier for a grounded vehicle to overcome traction.
var stability_yaw_ground_multiplier = 2.0
## A multiplier for the torque used to keep the vehicle upright while airborne.
var stability_upright_spring = 1.0
## A multiplier for the torque used to dampen rotation while airborne.
var stability_upright_damping = 1000.0


## Maximum motor torque in NM.
var max_torque = 300.0
## Maximum motor RPM.
var max_rpm = 7000.0
## Idle motor RPM.
var idle_rpm = 1000.0
## Percentage of torque produced across the RPM range.
var torque_curve : Curve
## Variable motor drag based on RPM.
var motor_drag = 0.005
## Constant motor drag.
var motor_brake = 10.0
## Moment of inertia for the motor.
var motor_moment = 0.5
## The motor will use this rpm when launching from a stop.
var clutch_out_rpm = 3000.0
## Max clutch torque as a ratio of max motor torque.
var max_clutch_torque_ratio = 1.6


## Transmission gear ratios, the size of the array determines the number of gears
var gear_ratios = [ 3.8, 2.3, 1.7, 1.3, 1.0, 0.8 ] 
## Final drive ratio
var final_drive = 3.2
## Reverse gear ratio
var reverse_ratio = 3.3
## Time it takes to change gears on up shifts in seconds
var shift_time = 0.3
## Enables automatic gear changes
var automatic_transmission = true
## Timer to prevent the automatic gear shifts changing gears too quickly 
## in milliseconds
var automatic_time_between_shifts = 1000.0
## Drivetrain inertia
var gear_inertia = 0.02


## Torque delivered to the front wheels vs the rear wheels.
## Value of 1 is FWD, a value of 0 is RWD, anything in between is AWD.
var front_torque_split = 0.0
## When enabled, the torque split will change based on wheel slip.
var variable_torque_split = false
## Torque split to interpolate toward when there is wheel slip. Variable Torque
## Split must be enabled.
var front_variable_split = 0.0
## How quickly to interpolate between torque splits in seconds.
var variable_split_speed = 1.0
## The wheels of the axle will be forced to spin the same speed if there
## is at least this much torque applied. Keeps vehicle from spinning one wheel.
## Torque is measured after multiplied by the current gear ratio.
## Negative values will disable.
var front_locking_differential_engage_torque = 200.0
## The amount of torque vectoring to apply to the axle based on steering input.
## Only functions if the differential is locked.
## A value of 1.0 would apply all torque to the outside wheel.
var front_torque_vectoring = 0.0
## The wheels of the axle will be forced to spin the same speed if there
## is at least this much torque applied. Keeps vehicle from spinning one wheel.
## Torque is measured after multiplied by the current gear ratio.
## Negative values will disable.
var rear_locking_differential_engage_torque = 200.0
## The amount of torque vectoring to apply to the axle based on steering input.
## Only functions if the differential is locked.
## A value of 1.0 would apply all torque to the outside wheel.
var rear_torque_vectoring = 0.0


## Vehicle mass in kilograms.
var vehicle_mass = 1500.0
## The percentage of the vehicle mass over the front axle.
var front_weight_distribution = 0.5
## The center of gravity is calculated from the front weight distribution
## with the height centered on the wheel raycast positions. This will offset
## the height from that calculated position.
var center_of_gravity_height_offset = -0.2
## Multiplies the calculated inertia by this value.
## Greater inertia values will cause more force to be
## required to rotate the car.
var inertia_multiplier = 1.2

## The amount of suspension travel in meters.
var front_spring_length = 0.15
## How much the spring is compressed when the vehicle is at rest.
## This is used to calculate the approriate spring rate for the wheel.
## A value of 0 would be a fully compressed spring.
var front_resting_ratio = 0.5
## Damping ratio is used to calculate the damping forces on the spring.
## A value of 1 would be critically damped. Passenger cars typically have a
## ratio around 0.3, while a race car could be as high as 0.9.
var front_damping_ratio = 0.4
## Bump damping multiplier applied to the damping force calculated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
var front_bump_damp_multiplier = 0.6667
## Rebound damping multiplier applied to the damping force calculated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
var front_rebound_damp_multiplier = 1.5
## Antiroll bar stiffness as a ratio to spring stiffness.
var front_arb_ratio = 0.25
## Wheel camber isn't simulated, but giving the raycast a slight angle helps
## with simulation stability. Measured in radians.
var front_camber = 0.01745329
## Toe of the tires measured in radians.
var front_toe = 0.01
## Multiplier for the force applied when the suspension is fully compressed.
## If the vehicle bounces off large bumps, reducing this will help.
var front_bump_stop_multiplier = 1.0
## If true the wheels of this axle will be aligned as if they were attached to
## a beam axle. This setting does not affect vehicle handling.
var front_beam_axle = false

## The amount of suspension travel in meters. Rear suspension typically has
## more travel than the front.
var rear_spring_length = 0.2
## How much the spring is compressed when the vehicle is at rest.
## This is used to calculate the approriate spring rate for the wheel.
## A value of 1 would be a fully compressed spring. With a value of 0.5 the
## suspension will rest at the center of it's length.
var rear_resting_ratio = 0.5
## Damping ratio is used to calculate the damping forces on the spring.
## A value of 1 would be critically damped. Passenger cars typically have a
## ratio around 0.3, while a race car could be as high as 0.9.
var rear_damping_ratio = 0.4
## Bump damping multiplier applied to the damping force calulated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
var rear_bump_damp_multiplier = 0.6667
## Rebound damping multiplier applied to the damping force calulated from the
## damping ratio. A typical ratio for a passenger car is 2/3 bump damping to
## 3/2 rebound damping. Race cars typically run 3/2 bump to 2/3 rebound.
var rear_rebound_damp_multiplier = 1.5
## Antiroll bar stiffness as a ratio to spring stiffness.
var rear_arb_ratio = 0.25
## Wheel camber isn't simulated, but giving the raycast a slight angle helps
## with simulation stability.
var rear_camber = 0.01745329
## Toe of the tires measured in radians.
var rear_toe = 0.01
## Multiplier for the force applied when the suspension is fully compressed.
## If the vehicle bounces off large bumps, reducing this will help.
var rear_bump_stop_multiplier = 1.0
## If true the wheels of this axle will be aligned as if they were attached to
## a beam axle. This setting does not affect vehicle handling.
var rear_beam_axle = false

## Represents the length of the tire contact patch in the brush tire model.
var contact_patch = 0.2
## Provides additional longitudinal grip when braking.
var braking_grip_multiplier = 1.5
## Tire force applied to the ground is also applied to the vehicle body as a
## torque centered on the wheel. 
var wheel_to_body_torque_multiplier = 1.0
## Represents tire stiffness in the brush tire model. Higher values increase
## the responsiveness of the tire.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
var tire_stiffnesses = { "Road" : 10.0, "Dirt" : 0.5, "Grass" : 0.5 }
## A multiplier for the amount of force a tire can apply based on the surface.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
var coefficient_of_friction = { "Road" : 3.0, "Dirt" : 2.4, "Grass" : 2.0 }
## A multiplier for the amount of rolling resistance force based on the surface.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
var rolling_resistance = { "Road" : 1.0, "Dirt" : 2.0, "Grass" : 4.0 }
## A multiplier to provide more grip based on the amount of lateral wheel slip.
## This can be used to keep vehicles from sliding a long distance, but may provide
## unrealistically high amounts of grip.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
var lateral_grip_assist = { "Road" : 0.05, "Dirt" : 0.0, "Grass" : 0.0}
## A multiplier to adjust longitudinal grip to differ from lateral grip.
## Useful for allowing vehicles to have wheel spin and maintain high lateral grip.
## Surface detection uses node groups to identify the surface, so make sure
## your staticbodies and rigidbodies belong to one of these groups.
var longitudinal_grip_ratio = { "Road" : 0.5, "Dirt": 0.5, "Grass" : 0.5}
## Tire radius in meters
var front_tire_radius = 0.3
## Tire width in millimeters. The width doesn't directly affect tire friction,
## but reduces the effects of tire load sensitivity.
var front_tire_width = 245.0
## Wheel mass in kilograms.
var front_wheel_mass = 15.0
## Tire radius in meters
var rear_tire_radius = 0.3
## Tire width in millimeters. The width doesn't directly affect tire friction,
## but reduces the effects of tire load sensitivity.
var rear_tire_width = 245.0
## Wheel mass in kilograms.
var rear_wheel_mass = 15.0


## The drag coefficient quantifies how much [b]drag[/b] (force against thrust)
## the vehicle receives when moving through air. In the drag equation,
## a lower drag coefficient means the vehicle will experience less drag
## force, allowing it to move faster.
## [br]Typically, the drag coefficient is assumed from the shape of the
## body, where more teardrop-shaped bodies experience a lower drag coefficient.
## Un-streamlined cylindrical bodies have a drag coefficient of
## around [code]0.80[/code], while more streamlined teardrop-shaped bodies 
## can have a drag coefficient as low as [code]0.05[/code], or even lower.
## [br]As a more relevant example, most cars have drag coefficients
## around [code]0.40[/code].
var coefficient_of_drag = 0.3
## From [url=https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/density.html#:~:text=Halving%20the%20density%20halves%20the,above%20which%20it%20cannot%20fly.]NASA[/url]:
## [i]"Halving the density halves the lift, halving the density halves the drag. The [lb]air[rb] density depends on the type of [lb]air[rb] and the depth of the [lb]air[rb]. In the atmosphere, air density decreases as altitude increases. This explains why airplanes have a flight ceiling, an altitude above which it cannot fly."[/i]
var air_density = 1.225
## The amount of surface area the front-facing part of the vehicle has,
## in meters squared ([code]m^2[/code]).
## [br][br]
## [b]Note:[/b] You do not have to calculate this value to be exact,
## a rough estimate - or even something completely different, depending
## on the result you want - will do.
var frontal_area = 2.0

const ANGULAR_VELOCITY_TO_RPM = 60.0 / TAU

var wheel_array = []
var axles = []
var front_axle
var rear_axle
var drive_wheels = []

## Controller Inputs: An external script should set these values
var throttle_input = 0.0
var steering_input = 0.0
var brake_input = 0.0
var handbrake_input = 0.0
var clutch_input = 0.0
################################################################

var is_ready = false
var local_velocity = Vector3.ZERO
var previous_global_position = Vector3.ZERO
var speed = 0.0
var motor_rpm = 1000.0

var steering_amount = 0.0
var steering_exponent_amount = 0.0
var true_steering_amount = 0.0
var throttle_amount = 0.0
var brake_amount = 0.0
var clutch_amount = 0.0
var current_gear = 1
var requested_gear = 1
var torque_output = 0.0
var clutch_torque = 0.0
var max_clutch_torque = 0.0
var drive_axles_inertia = 0.0
var complete_shift_delta_time = 0.0
var last_shift_delta_time = 0.0
var average_drive_wheel_radius = 0.0
var current_torque_split = 0.0
var true_torque_split = 0.0
var brake_force = 0.0
var max_brake_force = 0.0
var handbrake_force = 0.0
var max_handbrake_force = 0.0
var is_braking = false
var motor_is_redline = false
var is_shifting = false
var is_up_shifting = false
var need_clutch = false
var tcs_active = false
var stability_active = false
var stability_yaw_torque = 0.0
var stability_torque_vector = Vector3.ZERO
var front_axle_position = Vector3.ZERO
var rear_axle_position = Vector3.ZERO

var delta_time = 0.0

var vehicle_inertia = Vector3(1000,2000,1000)
var current_gravity = Vector3(0,-9.81,0)
var tick_linear = Vector3.ZERO
var tick_angular = Vector3.ZERO
var drive_request = 0.0
var brake_request = 0.0
var launch_accel = 8.0
var visual_origin_offset = 0.43
var arcade_shift_cooldown = 0.0
var wheelbase_m = 2.7
var pending_contacts = []
var nitro_accel = 0.0
var active_contacts = 0
var drift_blend = 0.0

class Axle:
	var wheels = []
	var is_drive_axle = false
	var inertia = 0.0
	var handbrake = false
	var brake_bias = 0.5
	var rotation_split = 0.5
	var applied_split = 0.5
	var torque_vectoring = 0.0
	var suspension_compression_left = 0.0
	var suspension_compression_right = 0.0
	var tire_size_correction = 0.0
	var differential_lock_torque = 0.0
	
	func get_spin() -> float:
		var spin = 0.0
		for wheel in wheels:
			spin = max(spin, wheel.spin)
		return spin * tire_size_correction
	
	func get_average_spin() -> float:
		var spin = 0.0
		for wheel in wheels:
			spin += wheel.spin
		return spin / wheels.size()
	
	func get_max_wheel_slip_y() -> float:
		var slip = 0.0
		for wheel in wheels:
			slip = max(slip, wheel.slip_vector.y)
		return slip

func _ready():
	set_physics_process(false)
	initialize()

func _integrate_forces(state : PhysicsDirectBodyState):
	current_gravity = state.total_gravity
	for i in range(state.get_contact_count()):
		var other=state.get_contact_collider_object(i)
		if other is RigidBody and other.collision_layer==2:
			var up=state.transform.basis.y
			var spin=state.angular_velocity.dot(up)
			state.angular_velocity-=up*(spin-clamp(spin,-1.35,1.35))
			break

func initialize():
	# Check to verify that surface types are provided
	if tire_stiffnesses.size() == 0:
		push_error("No surface types provided for tire stiffness")
		return
	
	if coefficient_of_friction.size() == 0:
		push_error("No surface types provided for coefficient of friction")
		return
	
	if rolling_resistance.size() == 0:
		push_error("No surface types provided in rolling resistance")
		return
	
	if lateral_grip_assist.size() == 0:
		push_error("No surface types provided in lateral grip assist")
		return
	
	if longitudinal_grip_ratio.size() == 0:
		push_error("No surface types provided in longitudinal grip ratio")
		return
	
	var default_surface : String = tire_stiffnesses.keys()[0]
	
	mass = vehicle_mass
	var center_of_gravity = calculate_center_of_gravity(front_weight_distribution)
	center_of_gravity.y += center_of_gravity_height_offset
	max_clutch_torque = max_torque * max_clutch_torque_ratio
	
	front_axle = Axle.new()
	front_axle.wheels.append(front_left_wheel)
	front_axle.wheels.append(front_right_wheel)
	front_axle.torque_vectoring = front_torque_vectoring
	front_left_wheel.opposite_wheel = front_right_wheel
	front_left_wheel.beam_axle = 1.0 if front_beam_axle else 0.0
	front_right_wheel.opposite_wheel = front_left_wheel
	front_right_wheel.beam_axle = -1.0 if front_beam_axle else 0.0
	rear_axle = Axle.new()
	rear_axle.wheels.append(rear_left_wheel)
	rear_axle.wheels.append(rear_right_wheel)
	rear_axle.torque_vectoring = rear_torque_vectoring
	rear_left_wheel.opposite_wheel = rear_right_wheel
	rear_left_wheel.beam_axle = 1.0 if rear_beam_axle else 0.0
	rear_right_wheel.opposite_wheel = rear_left_wheel
	rear_right_wheel.beam_axle = -1.0 if rear_beam_axle else 0.0
	rear_axle.handbrake = true
	
	axles.append(front_axle)
	axles.append(rear_axle)
	
	wheel_array.append(front_left_wheel)
	wheel_array.append(front_right_wheel)
	wheel_array.append(rear_left_wheel)
	wheel_array.append(rear_right_wheel)
	
	var max_tire_radius = max(front_tire_radius, rear_tire_radius)
	front_axle.tire_size_correction = max_tire_radius / front_tire_radius
	rear_axle.tire_size_correction = max_tire_radius / rear_tire_radius
	
	front_axle.differential_lock_torque = front_locking_differential_engage_torque
	rear_axle.differential_lock_torque = rear_locking_differential_engage_torque
	
	for wheel in wheel_array:
		wheel.surface_type = default_surface
		wheel.tire_stiffnesses = tire_stiffnesses
		wheel.contact_patch = contact_patch
		wheel.braking_grip_multiplier = braking_grip_multiplier
		wheel.coefficient_of_friction = coefficient_of_friction
		wheel.rolling_resistance = rolling_resistance
		wheel.lateral_grip_assist = lateral_grip_assist
		wheel.longitudinal_grip_ratio = longitudinal_grip_ratio
		wheel.wheel_to_body_torque_multiplier = wheel_to_body_torque_multiplier
	
	var front_weight_per_wheel = vehicle_mass * front_weight_distribution * 4.9
	var front_spring_rate = calculate_spring_rate(front_weight_per_wheel, front_spring_length, front_resting_ratio)
	var front_damping_rate = calculate_damping(front_weight_per_wheel, front_spring_rate, front_damping_ratio)
	
	for wheel in front_axle.wheels:
		wheel.wheel_mass = front_wheel_mass
		wheel.tire_radius = front_tire_radius
		wheel.tire_width = front_tire_width
		wheel.steering_ratio = front_steering_ratio
		wheel.spring_length = front_spring_length
		wheel.spring_rate = front_spring_rate
		wheel.antiroll = front_spring_rate * front_arb_ratio
		wheel.slow_bump = front_damping_rate * front_bump_damp_multiplier
		wheel.slow_rebound = front_damping_rate * front_rebound_damp_multiplier
		wheel.fast_bump = front_damping_rate * front_bump_damp_multiplier * 0.5
		wheel.fast_rebound = front_damping_rate * front_rebound_damp_multiplier * 0.5
		wheel.bump_stop_multiplier = front_bump_stop_multiplier
		wheel.mass_over_wheel = vehicle_mass * front_weight_distribution * 0.5
		wheel.abs_pulse_time = front_abs_pulse_time
		wheel.abs_spin_difference_threshold = -abs(front_abs_spin_difference_threshold)
	
	var rear_weight_per_wheel = vehicle_mass * (1.0 - front_weight_distribution) * 4.9
	var rear_spring_rate = calculate_spring_rate(rear_weight_per_wheel, rear_spring_length, rear_resting_ratio)
	var rear_damping_rate = calculate_damping(rear_weight_per_wheel, rear_spring_rate, rear_damping_ratio)
	
	for wheel in rear_axle.wheels:
		wheel.wheel_mass = rear_wheel_mass
		wheel.tire_radius = rear_tire_radius
		wheel.tire_width = rear_tire_width
		wheel.steering_ratio = rear_steering_ratio
		wheel.spring_length = rear_spring_length
		wheel.spring_rate = rear_spring_rate
		wheel.antiroll = rear_spring_rate * rear_arb_ratio
		wheel.slow_bump = rear_damping_rate * rear_bump_damp_multiplier
		wheel.slow_rebound = rear_damping_rate * rear_rebound_damp_multiplier
		wheel.fast_bump = rear_damping_rate * rear_bump_damp_multiplier * 0.5
		wheel.fast_rebound = rear_damping_rate * rear_rebound_damp_multiplier * 0.5
		wheel.bump_stop_multiplier = rear_bump_stop_multiplier
		wheel.mass_over_wheel = vehicle_mass * (1.0 - front_weight_distribution) * 0.5
		wheel.abs_pulse_time = rear_abs_pulse_time
		wheel.abs_spin_difference_threshold = -abs(rear_abs_spin_difference_threshold)
	
	var wheel_base = rear_left_wheel.translation.z - front_left_wheel.translation.z
	var front_track_width = front_right_wheel.translation.x - front_left_wheel.translation.x
	var front_ackermann = (atan((wheel_base * tan(max_steering_angle)) / (wheel_base - (front_track_width * 0.5 * tan(max_steering_angle)))) / max_steering_angle) - 1.0
	var rear_track_width = rear_right_wheel.translation.x - rear_left_wheel.translation.x
	var rear_ackermann = (atan((wheel_base * tan(max_steering_angle)) / (wheel_base - (rear_track_width * 0.5 * tan(max_steering_angle)))) / max_steering_angle) - 1.0
	
	front_left_wheel.ackermann = front_ackermann
	front_left_wheel.rotation.z = -front_camber
	front_left_wheel.toe = -front_toe
	front_right_wheel.ackermann = -front_ackermann
	front_right_wheel.rotation.z = front_camber
	front_right_wheel.toe = front_toe
	rear_left_wheel.ackermann = rear_ackermann
	rear_left_wheel.rotation.z = -rear_camber
	rear_left_wheel.toe = -rear_toe
	rear_right_wheel.ackermann = -rear_ackermann
	rear_right_wheel.rotation.z = rear_camber
	rear_right_wheel.toe = rear_toe
	
	if front_brake_bias < 0.0:
		var front_axle_spring_force = calculate_axle_spring_force(0.6, front_spring_length, front_spring_rate)
		var total_spring_froce = front_axle_spring_force + calculate_axle_spring_force(0.4, rear_spring_length, rear_spring_rate)
		front_brake_bias = front_axle_spring_force / total_spring_froce
	
	front_axle.brake_bias = front_brake_bias
	rear_axle.brake_bias = 1.0 - front_brake_bias
	
	for wheel in wheel_array:
		wheel.initialize()
	
	if front_torque_split > 0.0 or variable_torque_split:
		front_axle.is_drive_axle = true
	if front_torque_split < 1.0 or variable_torque_split:
		rear_axle.is_drive_axle = true
	
	for wheel in front_axle.wheels:
		front_axle.inertia += wheel.wheel_moment
		if front_axle.is_drive_axle:
			drive_axles_inertia += wheel.wheel_moment
			drive_wheels.append(wheel)
			wheel.is_driven = true
			average_drive_wheel_radius += wheel.tire_radius
	
	for wheel in rear_axle.wheels:
		rear_axle.inertia += wheel.wheel_moment
		if rear_axle.is_drive_axle:
			drive_axles_inertia += wheel.wheel_moment
			drive_wheels.append(wheel)
			wheel.is_driven = true
			average_drive_wheel_radius += wheel.tire_radius
	
	average_drive_wheel_radius /= drive_wheels.size()
	previous_global_position = global_transform.origin
	
	calculate_brake_force()
	
	is_ready = true

func tick_vehicle(delta : float) -> void:
	if not is_ready or delta <= 0.0:
		return
	delta_time += delta
	tick_linear = linear_velocity
	tick_angular = angular_velocity
	local_velocity = global_transform.basis.xform_inv(tick_linear)
	speed = Vector2(local_velocity.x,local_velocity.z).length()
	process_steering(delta)
	process_braking(delta)
	# Arcade gearbox: positive drive torque is not dependent on a one-frame wheel-spin/clutch feedback loop.
	throttle_amount = move_toward(throttle_amount, throttle_input, delta * 9.0)
	var forward_speed = abs(local_velocity.z)
	arcade_shift_cooldown = max(0.0,arcade_shift_cooldown-delta)
	var ratio = abs(get_gear_ratio(current_gear))
	var wheel_rpm = forward_speed/max(0.1,average_drive_wheel_radius)*ratio*ANGULAR_VELOCITY_TO_RPM
	if current_gear > 0 and arcade_shift_cooldown<=0.0:
		if wheel_rpm > max_rpm*0.90 and current_gear < gear_ratios.size():
			current_gear += 1
			arcade_shift_cooldown = 0.35
		elif current_gear > 1 and wheel_rpm < max_rpm*0.40:
			current_gear -= 1
			arcade_shift_cooldown = 0.35
	ratio = abs(get_gear_ratio(current_gear))
	wheel_rpm = forward_speed/max(0.1,average_drive_wheel_radius)*ratio*ANGULAR_VELOCITY_TO_RPM
	var target_rpm = clamp(max(idle_rpm + throttle_amount*1250.0,wheel_rpm),idle_rpm,max_rpm)
	motor_rpm = lerp(motor_rpm,target_rpm,1.0-exp(-12.0*delta))
	var torque = get_torque_at_rpm(max(motor_rpm,max_rpm*0.35))*ratio/max(0.1,average_drive_wheel_radius)
	var max_drive = mass*launch_accel/(1.0+forward_speed*0.012)
	drive_request = min(max_drive,max(torque,mass*2.2))*throttle_amount*sign(current_gear)
	brake_request = mass*11.0*brake_amount
	tcs_active = false
	pending_contacts.clear()
	active_contacts=0
	process_forces(delta)
	# Evaluate all wheels against the same body velocity; apply each force as F*dt once.
	for hit in pending_contacts:
		apply_impulse(hit[0],hit[1]*delta)
	var drag = tick_linear * (0.5*air_density*frontal_area*coefficient_of_drag*tick_linear.length())
	apply_central_impulse(-drag*delta)
	if active_contacts>=2 and nitro_accel>0.0:
		apply_central_impulse(-global_transform.basis.z*mass*nitro_accel*delta)
	nitro_accel=0.0
	# Upright spring and pitch/roll damping; no automatic route steering.
	var up = global_transform.basis.y
	var tilt = up.cross(Vector3.UP)
	var omega = tick_angular - Vector3.UP*tick_angular.y
	var assist = tilt*mass*(5.0 if active_contacts>=2 else 2.0)-omega*mass*1.6
	apply_torque_impulse(assist*delta)
	stability_active=tilt.length()>0.1

# Original GEVP drivetrain helpers retained for reference; arcade tick does not call them.
func process_drag() -> void:
	var drag = 0.5 * air_density * pow(speed, 2.0) * frontal_area * coefficient_of_drag
	if drag > 0.0:
		add_central_force(-linear_velocity.normalized() * drag)

func process_braking(delta : float) -> void:
	if (brake_input < brake_amount):
		brake_amount -= braking_speed * delta
		if (brake_input > brake_amount):
			brake_amount = brake_input
	
	elif (brake_input > brake_amount):
		brake_amount += braking_speed * delta
		if (brake_input < brake_amount):
			brake_amount = brake_input
	
	if brake_amount > 0.0:
		is_braking = true
	else:
		is_braking = false
	
	brake_force = brake_amount * max_brake_force
	handbrake_force = handbrake_input * max_handbrake_force

func process_steering(delta : float) -> void:
	var max_angle = lerp(max_steering_angle, deg2rad(11.0), smoothstep(7.0, 48.0, speed))
	steering_amount = move_toward(steering_amount, steering_input, delta*(countersteer_speed if abs(steering_input)<abs(steering_amount) else steering_speed))
	# Do not cancel deliberate keyboard input during side contact.
	true_steering_amount = steering_amount
	for wheel in wheel_array:
		wheel.steer(true_steering_amount,max_angle)

func process_throttle(delta : float) -> void:
	var throttle_delta = throttle_speed * delta
	
	if (throttle_input < throttle_amount):
		throttle_amount -= throttle_delta
		if (throttle_input > throttle_amount):
			throttle_amount = throttle_input
	
	elif (throttle_input >= throttle_amount):
		throttle_amount += throttle_delta
		if (throttle_input < throttle_amount):
			throttle_amount = throttle_input
	
	## Cut throttle at redline and when shifting
	if motor_is_redline or is_shifting:
		throttle_amount = 0.0
	
	## Disengage clutch when shifting or below motor idle
	if need_clutch or is_shifting:
		clutch_amount = 1.0
	else:
		clutch_amount = clutch_input

func process_motor(delta : float) -> void:
	var drag_torque = motor_rpm * motor_drag
	torque_output = get_torque_at_rpm(motor_rpm) * throttle_amount
	## Adjust torque based on throttle input, clutch input, and motor drag
	torque_output -= drag_torque * (1.0 + (clutch_amount * (1.0 - throttle_amount)))
	
	## Prevent motor from outputting torque below idle or far beyond redline
	var new_rpm = motor_rpm
	new_rpm += ANGULAR_VELOCITY_TO_RPM * delta * torque_output / motor_moment
	motor_is_redline = false
	if new_rpm > max_rpm * 1.1 or new_rpm <= idle_rpm:
		torque_output = 0.0
		if new_rpm > max_rpm * 1.1:
			motor_is_redline = true
	
	motor_rpm += ANGULAR_VELOCITY_TO_RPM * delta * (torque_output - drag_torque) / motor_moment
	
	## Disengage clutch when near idle
	if motor_rpm < idle_rpm + 100:
		need_clutch = true
	elif new_rpm > max(clutch_out_rpm, idle_rpm):
		need_clutch = false
	
	motor_rpm = max(motor_rpm, idle_rpm)

func process_clutch(delta : float):
	if current_gear == 0:
		return
	
	## Formula to calculate the forces needed to keep the drivetrain and motor closely coupled
	var current_gear_ratio = get_gear_ratio(current_gear)
	var drive_inertia = motor_moment + (pow(abs(current_gear_ratio), 2.0) * gear_inertia) + drive_axles_inertia
	var drive_inertia_R = drive_inertia / (current_gear_ratio * current_gear_ratio)
	var reaction_torque = get_drive_wheels_reaction_torque() / current_gear_ratio
	var speed_difference = (motor_rpm / ANGULAR_VELOCITY_TO_RPM) - (get_drivetrain_spin() * current_gear_ratio)
	if speed_difference < 0.0:
		speed_difference = -sqrt(-speed_difference)
	var a = (motor_moment * drive_inertia_R * speed_difference) / delta
	var b = motor_moment * reaction_torque
	var c = drive_inertia_R * torque_output
	var clutch_factor = (1.0 - clutch_amount)
	var tcs_torque_reduction = 0.0
	clutch_torque = ((a - b + c)/(motor_moment + drive_inertia_R)) * clutch_factor
	clutch_torque = clamp(clutch_torque, -max_clutch_torque * clutch_factor, max_clutch_torque * clutch_factor)
	
	## Check if traction control is needed and adjust motor speed and clutch torque if needed
	if traction_control_max_slip > 0.0:
		var slip_y = 0.0
		for axle in axles:
			slip_y = max(slip_y, axle.get_max_wheel_slip_y())
		if slip_y > traction_control_max_slip:
			tcs_torque_reduction = torque_output
			clutch_torque = 0.0
			tcs_active = true
		else:
			tcs_active = false
	
	var clutch_reaction_torque = clutch_torque + tcs_torque_reduction
	var new_rpm = motor_rpm - ((ANGULAR_VELOCITY_TO_RPM * delta * clutch_reaction_torque) / motor_moment)
	if new_rpm < idle_rpm:
		new_rpm = idle_rpm
	if new_rpm < idle_rpm + 100:
		need_clutch = true
	elif new_rpm > max(clutch_out_rpm, idle_rpm):
		need_clutch = false
	if new_rpm > max_rpm * 1.1:
		new_rpm = max_rpm * 1.1
	
	motor_rpm = new_rpm

func process_transmission() -> void:
	if is_shifting:
		if delta_time > complete_shift_delta_time:
			complete_shift()
		return
	
	## For automatic transmissions to determine when to shift the current wheel speed and 
	## what the wheel speed would be without slip are used. This allows vehicles to spin the
	## tires without immediately shifting to the next gear.
	
	if automatic_transmission:
		var reversing = current_gear < 0
		var ideal_wheel_spin = speed / average_drive_wheel_radius
		var drivetrain_spin = get_drivetrain_spin()
		var real_wheel_spin = drivetrain_spin * get_gear_ratio(current_gear)
		var current_ideal_gear_rpm = abs(get_gear_ratio(current_gear)) * ideal_wheel_spin * ANGULAR_VELOCITY_TO_RPM
		var current_real_gear_rpm = real_wheel_spin * ANGULAR_VELOCITY_TO_RPM
		
		if current_gear == -1:
			reversing = true
		
		if not reversing:
			var previous_gear_rpm = 0.0
			if current_gear - 1 > 0:
				previous_gear_rpm = get_gear_ratio(current_gear - 1) * max(drivetrain_spin, ideal_wheel_spin) * ANGULAR_VELOCITY_TO_RPM
			
			
			if current_gear < gear_ratios.size():
				if current_gear > 0:
					if current_ideal_gear_rpm > max_rpm:
						if delta_time - last_shift_delta_time > shift_time:
							shift(1)
					if current_ideal_gear_rpm > max_rpm * 0.8 and current_real_gear_rpm > max_rpm:
						if delta_time - last_shift_delta_time > shift_time:
							shift(1)
				elif current_gear == 0 and motor_rpm > max(clutch_out_rpm, idle_rpm):
					shift(1)
			if current_gear - 1 > 0:
				if current_gear > 1 and previous_gear_rpm < 0.75 * max_rpm:
					if delta_time - last_shift_delta_time > shift_time:
						shift(-1)
		

func process_drive(delta : float) -> void:
	var current_gear_ratio = get_gear_ratio(current_gear)
	var drive_torque = 0.0
	var drive_inertia = motor_moment + pow(current_gear_ratio, 2) * gear_inertia
	var is_slipping = get_is_a_wheel_slipping()
	
	if current_gear != 0:
		drive_torque = clutch_torque * current_gear_ratio
	
	## Check for slip and adjust variable torque split
	if variable_torque_split:
		if is_slipping and throttle_amount > 0.1:
			current_torque_split = clamp(current_torque_split + (delta / variable_split_speed), 0.0, 1.0)
		else:
			current_torque_split = clamp(current_torque_split - (delta / variable_split_speed), 0.0, 1.0)
	
	## Same formula to keep the motor and drivetrain couple, but to keep the front and rear axles
	## coupled. Modified to allow for a torque split.
	true_torque_split = lerp(front_torque_split, front_variable_split, current_torque_split)
	var axle_a = front_axle
	var axle_b = rear_axle
	if true_torque_split <= 0.5:
		axle_a = rear_axle
		axle_b = front_axle
	# Torque split remains signed in reverse. Small differential correction cannot reverse an axle.
	var share_b = min(true_torque_split,1.0-true_torque_split)
	var transfer_torque = drive_torque*share_b
	var transfer_torque_2 = drive_torque-transfer_torque

	process_axle_drive(axle_b, transfer_torque, drive_inertia, delta)
	process_axle_drive(axle_a, transfer_torque_2, drive_inertia, delta)

func process_axle_drive(axle, torque : float, drive_inertia : float, delta : float) -> void:
	if not axle.is_drive_axle:
		torque = 0.0
		drive_inertia = 0.0
	
	var allow_abs = true
	
	## If the handbrake in engaged, disable the antilock brakes
	if axle.handbrake:
		brake_force += handbrake_force
		allow_abs = false
	
	## If enough torque is applied to the axle, lock to wheel speeds and add
	## torque vectoring
	if axle.is_drive_axle and axle.differential_lock_torque >= 0.0:
		if abs(torque) > axle.differential_lock_torque:
			axle.rotation_split = 0.5 + (axle.torque_vectoring * -steering_input)
			var couple_spin = axle.get_average_spin()
			axle.wheels[0].spin = couple_spin * axle.rotation_split * 2.0
			axle.wheels[1].spin = couple_spin * (1.0 - axle.rotation_split) * 2.0
			axle.rotation_split = (axle.rotation_split * 2.0) - 1.0
		elif torque != 0.0:
			var left_reaction_torque_ratio = -abs((axle.wheels[0].get_reaction_torque()) / torque)
			var right_reaction_torque_ratio = abs((axle.wheels[1].get_reaction_torque()) / torque)
			axle.rotation_split = max(axle.rotation_split, left_reaction_torque_ratio)
			axle.rotation_split = min(axle.rotation_split, right_reaction_torque_ratio)
	
	var rotation_sum = 0.0
	var split = (axle.rotation_split + 1.0) * 0.5
	axle.applied_split = axle.rotation_split
	rotation_sum += axle.wheels[0].process_torque(torque * split, drive_inertia, brake_force * 0.5 * axle.brake_bias, allow_abs, delta)
	rotation_sum += axle.wheels[1].process_torque(torque * (1.0 - split), drive_inertia, brake_force * 0.5 * axle.brake_bias, allow_abs, delta)
	axle.rotation_split = clamp(rotation_sum, -1.0, 1.0)

func process_forces(delta : float) -> void:
	## Spring compression values are kept for antiroll bar calculations
	for axle in axles:
		var previous_compression_left : float = axle.suspension_compression_left
		axle.suspension_compression_left = axle.wheels[0].process_forces(axle.suspension_compression_right, is_braking, delta)
		axle.suspension_compression_right = axle.wheels[1].process_forces(previous_compression_left, is_braking, delta)

func process_stability() -> void:
	var is_stability_on = false
	## Calculates the angle of the vehicle in relation to the direction of travel
	## and applies necessary stabilizing forces.
	if enable_stability:
		stability_yaw_torque = 0.0
		var plane_xz = Vector2(local_velocity.x, local_velocity.z)
		if plane_xz.y < 0 and plane_xz.length() > 1.0:
			plane_xz = plane_xz.normalized()
			var yaw_angle = 1.0 - abs(plane_xz.dot(Vector2.UP))
			if yaw_angle > stability_yaw_engage_angle and sign(angular_velocity.y) == sign(plane_xz.x):
				stability_yaw_torque = (yaw_angle - stability_yaw_engage_angle) * stability_yaw_strength
				stability_yaw_torque *= vehicle_inertia.y * clamp(abs(angular_velocity.y) - 0.5, 0.0, 1.0)
		
		stability_torque_vector = Vector3.ZERO
		if get_wheel_contact_count() < 3:
			stability_torque_vector = (global_transform.basis.y.cross(Vector3.UP) * vehicle_inertia * stability_upright_spring) + (-angular_velocity * stability_upright_damping)
			add_torque(stability_torque_vector)
		else:
			stability_yaw_torque *= stability_yaw_ground_multiplier
		
		if stability_yaw_torque:
			is_stability_on = true
			stability_yaw_torque *= sign(-local_velocity.x)
			add_torque(global_transform.basis.y * stability_yaw_torque)
	
	stability_active = is_stability_on

func manual_shift(count : int) -> void:
	if not automatic_transmission:
		shift(count)

func shift(count : int) -> void:
	if is_shifting:
		return
	
	## Handles gear change requests and timings
	requested_gear = current_gear + count
	
	if requested_gear <= gear_ratios.size() and requested_gear >= -1:
		if current_gear == 0:
			complete_shift()
		else:
			complete_shift_delta_time = delta_time + shift_time
			clutch_amount = 1.0
			is_shifting = true
			if count > 0:
				is_up_shifting = true

func complete_shift() -> void:
	## Called when it is time to complete a shift in progress
	if current_gear == -1:
		brake_amount = 0.0
	if requested_gear < current_gear:
		var wheel_spin = speed / average_drive_wheel_radius
		var requested_gear_rpm = abs(get_gear_ratio(requested_gear)) * wheel_spin * ANGULAR_VELOCITY_TO_RPM
		motor_rpm = lerp(motor_rpm, requested_gear_rpm, 0.5)
	current_gear = requested_gear
	last_shift_delta_time = delta_time
	is_shifting = false
	is_up_shifting = false

func get_wheel_contact_count() -> int:
	var contact_count = 0
	for wheel in wheel_array:
		if wheel.is_colliding():
			contact_count += 1
	return contact_count

func get_is_a_wheel_slipping() -> bool:
	var is_slipping = false
	for wheel in drive_wheels:
		if not wheel.limit_spin:
			is_slipping = true
	return is_slipping

func get_drivetrain_spin() -> float:
	if drive_wheels.size() == 0:
		return 0.0
	
	var drive_spin = 0.0
	for wheel in drive_wheels:
		drive_spin += wheel.spin
	
	return drive_spin / drive_wheels.size()

func get_drive_wheels_reaction_torque() -> float:
	var reaction_torque = 0.0
	for wheel in drive_wheels:
		reaction_torque += wheel.force_vector.y * wheel.tire_radius
	return reaction_torque

func get_gear_ratio(gear : int) -> float:
	if gear > 0:
		return gear_ratios[gear - 1] * final_drive
	elif gear == -1:
		return -reverse_ratio * final_drive
	else:
		return 0.0

func get_torque_at_rpm(lookup_rpm : float) -> float:
	var rpm_factor = clamp(lookup_rpm / max_rpm, 0.0, 1.0)
	var torque_factor = torque_curve.interpolate_baked(rpm_factor)
	return torque_factor * max_torque

func get_max_steering_slip_angle() -> float:
	var steering_slip = 0.0
	for wheel in front_axle.wheels:
		if abs(steering_slip) < abs(wheel.slip_vector.x):
			steering_slip = wheel.slip_vector.x
	return steering_slip

func calculate_average_tire_friction(weight : float, surface : String) -> float:
	var friction = 0.0
	for wheel in wheel_array:
		friction += wheel.get_friction(weight / wheel_array.size(), surface)
	return friction

func calculate_brake_force() -> void:
	var friction = calculate_average_tire_friction(vehicle_mass * 9.81, "Road")
	max_brake_force = ((friction * braking_grip_multiplier) * average_drive_wheel_radius) / wheel_array.size() * brake_force_multiplier
	max_handbrake_force = ((friction * braking_grip_multiplier * 0.05) / average_drive_wheel_radius)

func calculate_center_of_gravity(front_distribution : float) -> Vector3:
	front_axle_position = front_left_wheel.translation.linear_interpolate(front_right_wheel.translation, 0.5)
	rear_axle_position = rear_left_wheel.translation.linear_interpolate(rear_right_wheel.translation, 0.5)
	return rear_axle_position.linear_interpolate(front_axle_position, front_distribution)

func calculate_spring_rate(weight : float, spring_length : float, resting_ratio : float) -> float:
	var corrected_resting_ratio = (spring_length * resting_ratio) / spring_length
	var target_compression = spring_length * corrected_resting_ratio * 1000.0
	return weight / target_compression

func calculate_damping(weight : float, spring_rate : float, damping_ratio : float) -> float:
	# Spring rate is N/mm, damping is N/(mm/s), weight is N, mass is kg.
	return damping_ratio * 2.0 * sqrt(spring_rate*1000.0*weight/9.81)/1000.0

func calculate_axle_spring_force(compression : float, spring_length : float, spring_rate : float) -> float:
	return spring_length * compression * 1000.0 * spring_rate * 2.0

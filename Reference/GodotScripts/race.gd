extends Reference
const Catalog=preload("res://scripts/catalog.gd")
const Course=preload("res://scripts/course.gd")
const PhysicalRoad=preload("res://scripts/gevp3/road.gd")
const VehicleConfig=preload("res://scripts/gevp3/config.gd")
const DT=1.0/60.0
var track
var cars=[]
var bodies=[]
var elapsed=-3.0
var finishers=[]
var done=false
var finish_window=-1.0
var rank_cache=[0,1,2,3]
var previous_render=[]
var ai_cache=[]
var ai_clock=0
var paused=false
var running=false
var authoritative=false
var player_upgrade=0

func _init(map_id=0,types=[0,1,2,3]):
	track=Course.new(map_id)
	for i in range(4):
		var s=track.grid_s(i)
		var lane=track.grid_lane(i)
		var support=track.support_pose(s,lane,0.0,int(types[i]))
		var p=track.plan_point(s,lane)
		cars.append({"id":i,"type":int(types[i]),"s":s,"lane":lane,"wx":p.x,"wz":p.z,"v":0.0,"side":0.0,
			"yaw":0.0,"y":support.x,"contact_y":support.x,"vy":0.0,"pitch":support.y,"roll":support.z,
			"nitro":1,"boost_left":0.0,"boost_offset":0.0,"checkpoint":0,"supply":0,"recover":0.0,
			"lock":0.0,"time":-1.0,"rpm":0.13,"gas":0.0,"grounded":true,"rescues":0,"steer":0.0,
			"drifting":false,"braking":0.0,"gear":1,"stuck":0.0,"reverse_timer":0.0,"last_progress":s})
		ai_cache.append([0.0,0.0,0.0,false,false])

func attach(parent,visuals,host):
	bodies.clear()
	authoritative=host
	if not host: return
	PhysicalRoad.new().build(parent,track)
	var config=VehicleConfig.new()
	for i in range(4):
		var b=config.make(parent,visuals[i],cars[i],track)
		if b == null or not b.is_ready:
			push_error("Physics car failed to initialize: " + str(i))
			return false
		bodies.append(b)
		var level=player_upgrade if i==0 else 0
		b.launch_accel*=1.0+Catalog.UPGRADE_ACCEL*level
		b.max_torque*=1.0+Catalog.UPGRADE_ACCEL*level
		b.set_meta("top_speed",Catalog.CARS[cars[i].type][3]*(1.0+Catalog.UPGRADE_SPEED*level))
		for wheel in b.wheel_array:
			wheel.coefficient_of_friction=wheel.coefficient_of_friction.duplicate()
			wheel.coefficient_of_friction["Road"]*=1.0+Catalog.UPGRADE_GRIP*level
		if cars[i].time>=0.0:
			b.collision_layer=0
			b.collision_mask=1
		if elapsed>=0.0 and cars[i].time<0.0:
			b.mode=RigidBody.MODE_RIGID
			b.linear_velocity=-b.transform.basis.z*cars[i].v
	running=elapsed>=0.0
	paused=false
	return true

func set_paused(value):
	if not authoritative or bodies.empty() or paused==value: return
	paused=value
	for b in bodies:
		if not is_instance_valid(b) or b.collision_layer==0: continue
		if value:
			b.set_meta("paused_v",b.linear_velocity)
			b.set_meta("paused_w",b.angular_velocity)
			b.mode=RigidBody.MODE_STATIC
		elif running:
			b.mode=RigidBody.MODE_RIGID
			if b.has_meta("paused_v"):
				b.linear_velocity=b.get_meta("paused_v")
				b.angular_velocity=b.get_meta("paused_w")

func read_body(i):
	var c=cars[i]
	var b=bodies[i]
	var p=b.global_transform.origin-b.global_transform.basis.y*b.visual_origin_offset
	var old_s=c.s
	var q=track.motion_coords(old_s,p)
	# Measure progress without modifying the body's physical position.
	# Reject remote hairpin branches by keeping projection near previous progress.
	c.s=clamp(q.x,-8.0,track.length_m+8.0)
	c.lane=q.y
	c.wx=p.x
	c.wz=p.z
	c.y=p.y
	var e=b.global_transform.basis.get_euler()
	var dir=-b.global_transform.basis.z
	var heading=atan2(-dir.x,-dir.z)
	c.yaw=wrapf(track.heading(c.s)-heading,-PI,PI)
	c.pitch=e.x
	c.roll=e.z
	c.v=b.linear_velocity.dot(dir)
	c.vy=b.linear_velocity.y
	c.side=b.linear_velocity.dot(b.global_transform.basis.x)
	c.grounded=b.active_contacts>=2
	c.contact_y=track.mesh_height(c.s,clamp(c.lane,-track.width,track.width),true)
	c.rpm=clamp(b.motor_rpm/max(b.max_rpm,1.0),0.10,1.08)
	c.gear=b.current_gear
	c.steer=-b.true_steering_amount
	c.lock=max(0.0,c.lock-DT)
	if c.time<0.0 and c.s>old_s and abs(c.lane)<track.width+0.25:
		var next_gate=(c.checkpoint+1)*240.0
		if c.checkpoint<track.gate_count() and old_s<next_gate and c.s>=next_gate:
			c.checkpoint+=1

func ai(i,dt):
	var c=cars[i]
	var b=bodies[i]
	# Stuck timers update at 60 Hz; expensive look-ahead only every fourth tick per bot.
	if abs(c.v)<1.3 and elapsed>2.0 and c.gas>0.25:
		c.stuck+=dt
	else:
		c.stuck=max(0.0,c.stuck-dt*2.0)
	if c.stuck>1.5 and c.reverse_timer<=0.0:
		c.reverse_timer=1.45
		c.stuck=0.0
	if c.reverse_timer>0.0:
		c.reverse_timer-=dt
		var turn=0.85 if c.lane>0.0 else -0.85
		return [turn,0.0,1.0,false,false]
	if ai_clock%4!=i and elapsed>0.2: return ai_cache[i]
	var speed=abs(c.v)
	var limit=max(0.8,track.width-Catalog.BODY_BOUNDS[c.type][0]-0.55)
	var lane=clamp(track.grid_lane(i)*0.85+sin(c.s/90.0+i*1.6+track.seed_f)*0.55,-limit,limit)
	var target=Catalog.CARS[c.type][3]*0.88
	# Predict curvature before arriving rather than braking at contact.
	for d in [0.0,8.0,18.0,35.0,55.0]:
		var s=c.s+d
		var curve=abs(wrapf(track.heading(s+3.0)-track.heading(s-3.0),-PI,PI))/(6.0*max(0.65,track.metric(s)))
		var corner=sqrt(8.2*track.data[4]/max(0.0006,curve))
		target=min(target,sqrt(corner*corner+2.0*7.0*d))
	for j in range(4):
		if j==i or cars[j].time>=0.0: continue
		var other=cars[j]
		var gap=(other.s-c.s)*track.metric(c.s)
		if gap>-2.0 and gap<max(12.0,speed*0.6) and abs(other.lane-c.lane)<2.7:
			var left=other.lane-3.1
			var right=other.lane+3.1
			var left_ok=left>=-limit
			var right_ok=right<=limit
			if left_ok or right_ok:
				if left_ok and (not right_ok or abs(left-c.lane)<abs(right-c.lane)): lane=left
				else: lane=right
			if gap>0.8 and gap<6.0 and abs(other.lane-c.lane)<1.65:
				target=min(target,max(3.5,other.v+max(0.0,gap-3.0)*2.0))
	var ahead=clamp(speed*0.54+4.0,5.0,22.0)
	var goal=track.plan_point(c.s+ahead,clamp(lane,-limit,limit))
	var p=b.global_transform.origin
	goal.y=p.y
	var local=b.global_transform.basis.xform_inv(goal-p)
	var angle=atan2(local.x,-local.z)
	var steer=clamp(angle*2.15,-1.0,1.0)
	if abs(c.yaw)>0.9: target=min(target,10.0)
	var gas=clamp((target-c.v)*0.20+0.33,0.0,1.0)
	var brake=clamp((c.v-target-1.2)*0.16,0.0,1.0)
	if brake>0.05: gas=0.0
	var drive=[steer,gas,brake,false,c.nitro>0 and c.boost_left<=0.0 and c.v>18.0 and target>c.v+12.0 and abs(angle)<0.08]
	ai_cache[i]=drive
	return drive

func recover_car(c, roadside=false):
	var b=bodies[c.id]
	var s=max(track.grid_s(c.id),c.checkpoint*240.0+1.0)
	var lane=track.grid_lane(c.id)
	if roadside:
		s=clamp(c.s,track.grid_s(c.id),track.length_m-2.0)
		var safe_lane=max(0.0,track.width-Catalog.BODY_BOUNDS[c.type][0]-0.75)
		lane=clamp(c.lane,-safe_lane,safe_lane)
	var p=track.point(s,lane)
	var support=track.support_pose(s,lane,0.0,c.type)
	p.y=support.x+0.12
	# Only explicit recovery or a fallen/flipped car can reset. Contacts never reset pose.
	var basis=Basis(Vector3(support.y,track.heading(s),support.z))
	b.global_transform=Transform(basis,p+basis.y*b.visual_origin_offset)
	b.linear_velocity=Vector3.ZERO
	b.angular_velocity=Vector3.ZERO
	for w in b.wheel_array:
		w.spin=0.0
		w.force_vector=Vector2.ZERO
		w.previous_compression=0.0
		w.max_spring_length=w.spring_length
	c.drifting=false
	b.drift_blend=0.0
	b.current_gear=1
	b.requested_gear=1
	b.is_shifting=false
	b.motor_rpm=b.idle_rpm
	b.clutch_torque=0.0
	c.s=s
	c.lane=lane
	c.wx=p.x
	c.wz=p.z
	c.y=p.y
	c.v=0.0
	c.vy=0.0
	c.yaw=0.0
	c.pitch=support.y
	c.roll=support.z
	c.lock=2.0
	c.boost_left=0.0
	c.rescues+=1

func drive_vehicle(i,d,dt):
	var c=cars[i]
	var b=bodies[i]
	var gas=clamp(float(d[1]),0.0,1.0)
	var brake=clamp(float(d[2]),0.0,1.0)
	var steer=clamp(float(d[0]),-1.0,1.0)
	if d[3] and c.lock<=0.0:
		recover_car(c)
		return
	c.drifting=d.size()>5 and d[5] and brake>0.75 and b.current_gear>=0 and c.v>8.0 and abs(steer)>0.001 and c.grounded
	b.drift_blend=move_toward(b.drift_blend,1.0 if c.drifting else 0.0,dt*(5.0 if c.drifting else 3.0))
	b.handbrake_input=0.0
	if c.drifting:
		brake=0.0
	elif brake>0.0:
		gas=0.0
	# Direction selection is separate from automatic up/down shifts.
	if brake>0.75 and c.v<0.65 and c.v>-0.7 and b.current_gear>=0:
		b.current_gear=-1
		b.requested_gear=-1
		b.is_shifting=false
		b.clutch_torque=0.0
	elif gas>0.4 and c.v>-0.65 and b.current_gear<0:
		b.current_gear=1
		b.requested_gear=1
		b.is_shifting=false
		b.clutch_torque=0.0
	var reverse=b.current_gear<0
	b.steering_input=-steer
	b.throttle_input=brake if reverse else gas
	b.brake_input=gas if reverse else brake
	c.gas=b.throttle_input
	c.braking=b.brake_input
	# No forced velocity, no track-heading steering. Nitro is a longitudinal force.
	if c.time<0.0 and d.size()>4 and d[4] and c.nitro>0 and c.boost_left<=0.0 and not reverse and brake<0.1 and c.grounded:
		c.nitro-=1
		c.boost_left=5.0
	var supply=int(round(c.s/180.0))
	if not reverse and c.grounded and supply>c.supply and abs(c.s-supply*180.0)<3.5 and abs(c.lane-track.supply_lane(supply))<3.0:
		c.supply=supply
		c.boost_left=5.0
	if brake>0.1: c.boost_left=0.0
	c.boost_left=max(0.0,c.boost_left-dt)
	var cap=float(b.get_meta("top_speed"))+(5.55 if c.boost_left>0.0 else 0.0)
	if reverse:
		b.throttle_input*=clamp((8.0-abs(c.v))/2.0,0.0,1.0)
	else:
		b.throttle_input*=clamp((cap-c.v)/3.0,0.0,1.0)
	if c.boost_left>0.0 and c.grounded and c.v<cap:
		b.nitro_accel=lerp(0.35,3.2,smoothstep(0.0,0.9,5.0-c.boost_left))*clamp((cap-c.v)/3.0,0.0,1.0)
	b.tick_vehicle(dt)
	# Recovery is for leaving/falling through the course or overturning, not ordinary contact.
	if abs(c.lane)>track.width-1.0 and c.y<c.contact_y-0.60 and c.vy<0.0:
		recover_car(c,true)
	elif c.lock<=0.0 and (c.y<c.contact_y-3.0 or (b.transform.basis.y.y<0.05 and abs(c.v)<1.2 and c.stuck>2.5)):
		recover_car(c)

func step(dt,inputs):
	if done or not authoritative or bodies.size()!=4: return
	elapsed+=dt
	if elapsed<0.0: return
	if not running:
		running=true
		for b in bodies: b.mode=RigidBody.MODE_RIGID
		return
	previous_render=cars.duplicate(true)
	ai_clock+=1
	for i in range(4):
		if cars[i].time<0.0: read_body(i)
	for i in range(4):
		var c=cars[i]
		if c.time>=0.0:
			continue
		var d=inputs.get(i,[])
		if d.empty(): d=ai(i,dt)
		drive_vehicle(i,d,dt)
	update_order()
	var crossing_order=[]
	for i in rank_cache:
		var c=cars[i]
		if c.time>=0.0 or c.s<track.length_m or c.checkpoint<track.gate_count(): continue
		var fraction=clamp((track.length_m-previous_render[i].s)/max(0.0001,c.s-previous_render[i].s),0.0,1.0)
		c.time=max(0.0,elapsed-dt+fraction*dt)
		# Hide/disable finished opponents as previously; no invisible blocking body.
		bodies[i].collision_layer=0
		bodies[i].collision_mask=0
		bodies[i].mode=RigidBody.MODE_STATIC
		var slot=crossing_order.size()
		for j in range(crossing_order.size()):
			if c.time<cars[crossing_order[j]].time:
				slot=j
				break
		crossing_order.insert(slot,i)
	finishers+=crossing_order
	if finishers.size()==4: done=true
	if not finishers.empty():
		if finish_window<0.0: finish_window=elapsed+75.0
		if elapsed>=finish_window: done=true

func update_order():
	# Ranking depends on valid checkpoints and projected progress, not contact events.
	for pass_index in range(4):
		for k in range(rank_cache.size()-1):
			var a=cars[rank_cache[k]]
			var b=cars[rank_cache[k+1]]
			if a.time>=0.0 or b.time>=0.0: continue
			if b.checkpoint>a.checkpoint or (b.checkpoint==a.checkpoint and b.s>a.s+0.35):
				var id=rank_cache[k]
				rank_cache[k]=rank_cache[k+1]
				rank_cache[k+1]=id

func render_rows(alpha):
	if previous_render.size()!=cars.size(): return cars
	var rows=[]
	for i in range(cars.size()):
		var a=previous_render[i]
		var b=cars[i]
		if a.rescues!=b.rescues or b.time>=0.0:
			rows.append(b)
			continue
		var p=b.duplicate()
		for key in ["s","lane","wx","wz","y","contact_y","v","steer"]:
			p[key]=lerp(a[key],b[key],alpha)
		for key in ["pitch","roll"]: p[key]=lerp_angle(a[key],b[key],alpha)
		var heading=lerp_angle(track.heading(a.s)-a.yaw,track.heading(b.s)-b.yaw,alpha)
		p.yaw=wrapf(track.heading(p.s)-heading,-PI,PI)
		rows.append(p)
	return rows

func order():
	var list=finishers.duplicate()
	for i in rank_cache:
		if not list.has(i): list.append(i)
	return list

const PACKET_KEYS=["s","lane","v","y","yaw","pitch","roll","nitro","time","checkpoint","supply","rpm","grounded","rescues","boost_left","boost_offset","vy","contact_y","wx","wz","steer","gear","side","drifting"]
func packet():
	var rows=[]
	for c in cars:
		var row=[]
		for key in PACKET_KEYS: row.append(c[key])
		rows.append(row)
	return [elapsed,done,finishers.duplicate(),rows,rank_cache.duplicate()]

func accept(packet):
	if packet.size()!=5 or packet[3].size()!=4: return
	for row in packet[3]:
		if row.size()!=PACKET_KEYS.size(): return
	previous_render=cars.duplicate(true)
	elapsed=packet[0]
	done=packet[1]
	finishers=packet[2]
	rank_cache=packet[4].duplicate()
	for i in range(4):
		for k in range(PACKET_KEYS.size()): cars[i][PACKET_KEYS[k]]=packet[3][i][k]

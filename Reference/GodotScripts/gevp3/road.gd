extends Reference
# Only generated road, shoulder and visible guardrail geometry is collidable.
# Static shapes are prepared for the entire course once; visual chunks stream independently.
func add_surface(parent, faces, layer, group):
	if faces.size()==0: return
	var body=StaticBody.new()
	body.collision_layer=layer
	body.collision_mask=2 if layer==4 else 0
	var material=PhysicsMaterial.new()
	material.friction=0.12 if layer==4 else 0.65
	material.bounce=0.0
	body.physics_material_override=material
	body.add_to_group(group)
	var shape=ConcavePolygonShape.new()
	shape.set_faces(faces)
	var node=CollisionShape.new()
	node.shape=shape
	body.add_child(node)
	parent.add_child(body)

func build(parent,track):
	var root=Spatial.new()
	root.name="PhysicalCircuit"
	parent.add_child(root)
	var first=0 if track.loop_length>0 else track.drive_start()
	var last=int(track.loop_length) if track.loop_length>0 else track.drive_end()
	for start in range(first,last,96):
		var road=PoolVector3Array()
		var shoulder=PoolVector3Array()
		var rail=PoolVector3Array()
		var end=min(start+96,last)
		for s in range(start,end,2):
			var a=track.drive_row(s)
			var b=track.drive_row(s+2)
			for j in range(a.size()-1):
				var corners=[a[j],a[j+1],b[j],b[j+1]]
				var is_road=abs(track.drive_offsets[j])<=track.width and abs(track.drive_offsets[j+1])<=track.width
				for index in track.CELL_INDICES:
					if is_road: road.append(corners[index])
					else: shoulder.append(corners[index])
			for side in [-1,1]:
				rail.append_array(PoolVector3Array(track.rail_faces(s,side)))
		add_surface(root,road,1,"Road")
		add_surface(root,shoulder,1,"Dirt")
		add_surface(root,rail,4,"Barrier")
	return root

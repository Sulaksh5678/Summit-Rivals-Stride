extends Reference

static func read_array(stream, count):
	var result = stream.get_data(count)
	if result[0] != OK: return null
	return bytes2var(result[1])

static func texture_from_file(path,quality):
	var f = File.new()
	if f.open(path,File.READ) != OK: return null
	var bytes = f.get_buffer(f.get_len())
	f.close()
	var img = Image.new()
	var err = img.load_png_from_buffer(bytes) if path.ends_with(".png") else img.load_jpg_from_buffer(bytes)
	if err != OK: return null
	if quality==0 and max(img.get_width(),img.get_height())>512:
		var scale = 512.0/max(img.get_width(),img.get_height())
		img.resize(max(1,int(img.get_width()*scale)),max(1,int(img.get_height()*scale)),Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var tex = ImageTexture.new()
	tex.create_from_image(img,Texture.FLAG_FILTER|Texture.FLAG_MIPMAPS|Texture.FLAG_REPEAT)
	return tex

static func populate(parent,id,quality,staged = false):
	var folder = "res://assets/maps/"+str(id)+"/"
	var f = File.new()
	if f.open(folder+"mesh.json",File.READ) != OK: return false
	var parsed = JSON.parse(f.get_as_text())
	f.close()
	if parsed.error != OK: return false
	var rows = parsed.result
	if f.open(folder+"mesh.bin",File.READ) != OK: return false
	var sp = StreamPeerBuffer.new()
	sp.data_array = f.get_buffer(f.get_len())
	f.close()
	if sp.get_u32() != 0x314D504D: return false
	var count = sp.get_u32()
	if count != rows.size(): return false
	var textures = {}
	for k in range(count):
		var nv = sp.get_u32()
		var ni = sp.get_u32()
		var a = read_array(sp,8+nv*12)
		var b = read_array(sp,8+nv*12)
		var uv = read_array(sp,8+nv*8)
		var ii = read_array(sp,8+ni*4)
		if a == null or b == null or uv == null or ii == null: return false
		var row = rows[k]
		var mat = SpatialMaterial.new()
		mat.albedo_color = Color(row.color[0],row.color[1],row.color[2],row.color[3])
		mat.roughness = row.roughness
		mat.params_cull_mode = SpatialMaterial.CULL_DISABLED
		mat.flags_unshaded = row.unlit
		if row.tex != "":
			if not textures.has(row.tex): textures[row.tex] = texture_from_file(folder+row.tex,quality)
			mat.albedo_texture = textures[row.tex]
		if row.alpha != "OPAQUE":
			mat.flags_transparent = true
			if row.alpha == "MASK":
				mat.params_use_alpha_scissor = true
				mat.params_alpha_scissor_threshold = row.cutoff
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = a
		arrays[Mesh.ARRAY_NORMAL] = b
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = ii
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,mat)
		var instance = MeshInstance.new()
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
		if staged and k % 3 == 0: yield(parent.get_tree(), "idle_frame")
	return true

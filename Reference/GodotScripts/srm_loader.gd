extends Reference

const CACHE_KEY = "_srm_mesh_cache"

static func clear_cache():
	if Engine.has_meta(CACHE_KEY): Engine.remove_meta(CACHE_KEY)

static func load_srm(path, materials, variant = "default", body_paint = null):
	var key = path + ":" + str(variant) + ":" + str(body_paint)
	var cache = Engine.get_meta(CACHE_KEY) if Engine.has_meta(CACHE_KEY) else {}
	if cache.has(key):
		var existing = cache[key]
		cache.erase(key)
		cache[key] = existing
		return existing

	var f = File.new()
	if f.open(path, File.READ) != OK:
		return null
	var data = f.get_buffer(f.get_len())
	f.close()

	var spb = StreamPeerBuffer.new()
	spb.data_array = data
	spb.big_endian = false
	if spb.get_32() != 0x314D5253:
		return null

	var num_parts = spb.get_u8()
	var result = {}
	for _p in range(num_parts):
		var nlen = spb.get_u8()
		var nbytes = spb.get_data(nlen)
		var pname = nbytes[1].get_string_from_utf8()
		var cx = spb.get_float()
		var cy = spb.get_float()
		var cz = spb.get_float()
		var center = Vector3(cx, cy, cz)
		var num_buckets = spb.get_u8()

		var mesh = ArrayMesh.new()
		for sidx in range(num_buckets):
			var b_id = spb.get_u8()
			var vcount = spb.get_32()
			var icount = spb.get_32()

			var verts = PoolVector3Array()
			verts.resize(vcount)
			for i in range(vcount):
				verts[i] = Vector3(spb.get_float(), spb.get_float(), spb.get_float())

			var norms = PoolVector3Array()
			norms.resize(vcount)
			for i in range(vcount):
				norms[i] = Vector3(spb.get_float(), spb.get_float(), spb.get_float())

			var cols = PoolColorArray()
			cols.resize(vcount)
			for i in range(vcount):
				var original = Color8(spb.get_u8(), spb.get_u8(), spb.get_u8(), spb.get_u8())
				if body_paint != null and pname=="body" and b_id==0:
					var shade=clamp(max(original.r,max(original.g,original.b)),0.52,1.0)
					original=Color(body_paint.r*shade,body_paint.g*shade,body_paint.b*shade,original.a)
				cols[i] = original

			var idxs = PoolIntArray()
			idxs.resize(icount)
			for i in range(icount):
				idxs[i] = spb.get_32()

			var arrays = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_INDEX] = idxs
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if b_id < materials.size():
				mesh.surface_set_material(sidx, materials[b_id])

		result[pname] = {"center": center, "mesh": mesh}

	if cache.size() >= 6: cache.erase(cache.keys()[0])
	cache[key] = result
	Engine.set_meta(CACHE_KEY, cache)
	return result

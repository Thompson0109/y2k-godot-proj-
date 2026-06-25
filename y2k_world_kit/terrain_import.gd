@tool
extends EditorScript
##  Y2K TERRAIN IMPORTER  ----------------------------------------------------
##  Sculpts the five zones into your existing Terrain3D node from the generated
##  heightmap, with NO manual importer fiddling.
##
##  HOW TO RUN:
##    1. y2k_world_kit/ must be in res:// (same as the builder).
##    2. Open main.tscn (it contains the Terrain3D node).
##    3. Open this file, File ▸ Run.
##    4. The terrain reshapes to the master plan. Save the scene; Terrain3D
##       writes its region data to its data_directory automatically.
##
##  The r16 is 16-bit normalised; we decode it back to real metres using the
##  min/max stored in world_layout.json, build a 32-bit float Image, and feed
##  Terrain3D.data.import_images() at world origin with scale 1.0.
## ---------------------------------------------------------------------------

const R16_PATH := "res://y2k_world_kit/y2k_world_1024.r16"
const LAYOUT_PATH := "res://y2k_world_kit/world_layout.json"

func _run() -> void:
	var root := get_scene()
	if root == null:
		push_error("[TerrainImport] Open main.tscn first."); return
	var terrain := _find_terrain(root)
	if terrain == null:
		push_error("[TerrainImport] No Terrain3D node found in the scene."); return

	var meta := _load_meta()
	if meta.is_empty(): return
	var n: int = int(meta["world_size"])
	var hmin: float = float(meta["height_min"])
	var hmax: float = float(meta["height_max"])

	var f := FileAccess.open(R16_PATH, FileAccess.READ)
	if f == null:
		push_error("[TerrainImport] Cannot read " + R16_PATH); return
	var raw := f.get_buffer(f.get_length())
	f.close()
	if raw.size() != n * n * 2:
		push_error("[TerrainImport] r16 size mismatch: got %d, expected %d" % [raw.size(), n * n * 2])
		return

	# decode u16 LE -> metres -> float32 buffer
	var span := hmax - hmin
	var floats := PackedFloat32Array(); floats.resize(n * n)
	var idx := 0
	for i in range(n * n):
		var u := raw.decode_u16(i * 2)
		floats[idx] = hmin + (float(u) / 65535.0) * span
		idx += 1
	var fbytes := floats.to_byte_array()
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, fbytes)

	# import at origin, no offset, scale 1.0 (values are already real metres)
	terrain.data.import_images([img, null, null], Vector3.ZERO, 0.0, 1.0)
	print("[TerrainImport] Imported %dx%d heightmap, range %.1f..%.1f m. Save the scene." % [n, n, hmin, hmax])

func _load_meta() -> Dictionary:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		push_error("[TerrainImport] Cannot read " + LAYOUT_PATH); return {}
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	return d.get("meta", {})

func _find_terrain(n: Node) -> Node:
	if n.get_class() == "Terrain3D":
		return n
	for c in n.get_children():
		var r := _find_terrain(c)
		if r: return r
	return null

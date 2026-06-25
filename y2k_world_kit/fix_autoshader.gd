@tool
extends EditorScript
##  AUTOSHADER CONFIG (optional) ----------------------------------------------
##  If you want to keep using the autoshader, this sets it to a known-good state:
##  grass (slot 0) on flat ground, rock (slot 1) on slopes. Run, then save.
##
##  But if the autoshader keeps painting the wrong texture in the wrong place,
##  the cause is almost always one of:
##    1. Your regions are in MANUAL shading mode (common if the terrain existed
##       before you enabled the autoshader). The autoshader then does nothing and
##       your old manual paint shows through. FIX: select the *Autoshader tool* in
##       the Terrain3D toolbar and paint over the whole map once to convert regions.
##    2. base/overlay IDs are swapped (rock as base => rock everywhere flat).
##    3. auto_slope too low/high => rock creeps onto flats or never appears.
##  The 100% deterministic alternative is manual slope painting — see REVISION_NOTES.
## ---------------------------------------------------------------------------

const BASE_TEX_ID := 0     # grass  (Ground037)
const OVERLAY_TEX_ID := 1  # rock   (Rock023)
const AUTO_SLOPE := 8.0     # higher = rock only on steeper faces
const AUTO_HEIGHT_REDUCTION := 0.0

func _run() -> void:
	var root := get_scene()
	var terrain := _find_terrain(root)
	if terrain == null:
		push_error("[Autoshader] No Terrain3D node found."); return
	var mat = terrain.get("material")
	if mat == null:
		push_error("[Autoshader] Terrain3D has no material."); return

	# enable autoshader + set base/overlay/slope (param names per Terrain3D material)
	if mat.has_method("set_auto_shader"):
		mat.set_auto_shader(true)
	for pair in [["auto_base_texture", BASE_TEX_ID],
				 ["auto_overlay_texture", OVERLAY_TEX_ID],
				 ["auto_slope", AUTO_SLOPE],
				 ["auto_height_reduction", AUTO_HEIGHT_REDUCTION]]:
		if mat.has_method("set_shader_param"):
			mat.set_shader_param(pair[0], pair[1])
	print("[Autoshader] base=", BASE_TEX_ID, " overlay=", OVERLAY_TEX_ID,
		" slope=", AUTO_SLOPE, ". Now select the Autoshader TOOL and paint over",
		" the map to convert any manual-mode regions, then save.")

func _find_terrain(n: Node) -> Node:
	if n.get_class() == "Terrain3D":
		return n
	for c in n.get_children():
		var r := _find_terrain(c)
		if r: return r
	return null

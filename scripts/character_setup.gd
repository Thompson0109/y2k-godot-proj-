extends Node
## One-stop animation setup for a Sketchfab-exported Mixamo character.
## This version (v3) prints comprehensive diagnostics so we can pinpoint
## any setup failure from the Output console.

@export var target_animation_player: AnimationPlayer
@export var character_root: Node3D
@export var animation_directory: String = "res://assets/animations/"
@export var strip_bone_suffixes: bool = true
## When true, after building the library, plays "idle" directly so you can
## visually confirm the animation library is wired correctly (independent
## of whether the player controller's AnimationPlayer reference is good).
@export var auto_play_idle_for_test: bool = true

@export var name_map: Dictionary = {
	"Walking": "walk",
	"Jog_Forward": "jog",
	"Left_Strafe_Walking": "strafe_left",
	"Right_Strafe_Walking": "strafe_right",
	"Roundhouse_Kick": "kick",
	"Walking_Turn_180": "turn_180",
	"Idle": "idle",
	"TURN_ANIM": "turn_embedded",
}

var _skeleton: Skeleton3D
var _bone_renames: Dictionary = {}
## Map of every plausible spelling of a bone name → its canonical name in
## the renamed skeleton. Built once after _rename_bones() so we can match
## tracks coming from sources with any of Godot's sanitization variants
## (Skeleton3D bones replace ':' with '_'; Node3D names strip ':' entirely).
var _bone_lookup: Dictionary = {}


func _ready() -> void:
	print("\n──── CharacterSetup v3 starting ────")

	# Auto-discovery fallback for the typed-Node @export not resolving
	if target_animation_player == null:
		var p := get_parent()
		if p != null:
			target_animation_player = p.find_child("AnimationPlayer", false, false) as AnimationPlayer
			if target_animation_player != null:
				print("  ✓ auto-found AnimationPlayer on parent")
	if character_root == null:
		var p2 := get_parent()
		if p2 != null:
			var by_name := p2.find_child("CharacterModel", false, false)
			if by_name is Node3D:
				character_root = by_name as Node3D
				print("  ✓ auto-found CharacterModel on parent")

	if target_animation_player == null:
		push_error("CharacterSetup: target_animation_player still null after fallback")
		return
	if character_root == null:
		push_error("CharacterSetup: character_root still null after fallback")
		return

	print("  target_animation_player: %s" % target_animation_player.get_path())
	print("  character_root:          %s" % character_root.get_path())

	_skeleton = _find_node_of_type(character_root, "Skeleton3D")
	if _skeleton == null:
		push_error("  ✗ no Skeleton3D found inside character_root")
		_dump_tree(character_root, "    ")
		return
	print("  skeleton:                %s  (%d bones)" %
		[_skeleton.get_path(), _skeleton.get_bone_count()])

	if strip_bone_suffixes:
		_rename_bones()
		print("  bones renamed: %d  (sample: %s)" %
			[_bone_renames.size(), _sample_renames()])

	_build_bone_lookup()
	print("  bone lookup keys: %d  (covers _ : and no-separator variants)" %
		_bone_lookup.size())

	# List the first few final bone names so we know what we're targeting
	print("  final bones (first 6): %s" % _first_n_bones(6))

	var library := AnimationLibrary.new()
	_load_embedded_character_animations(library)
	_load_external_animations(library)

	if target_animation_player.has_animation_library(""):
		target_animation_player.remove_animation_library("")
	target_animation_player.add_animation_library("", library)

	var names := library.get_animation_list()
	print("  library ready: %d animations → %s" % [names.size(), str(names)])

	# Auto-play to test the library independently of the controller
	if auto_play_idle_for_test:
		var test: String = "idle" if library.has_animation("idle") else (names[0] if names.size() > 0 else "")
		if test != "":
			target_animation_player.play(test)
			print("  TEST PLAY: '%s' — if character still T-poses, tracks aren't resolving to bones" % test)
		else:
			print("  TEST PLAY: skipped (library empty)")

	print("──── CharacterSetup done ────\n")


# ── bone renaming ────────────────────────────────────────────────────────
func _rename_bones() -> void:
	var regex := RegEx.new()
	regex.compile("_\\d+$")
	for i in _skeleton.get_bone_count():
		var current := _skeleton.get_bone_name(i)
		var stripped := regex.sub(current, "")
		if stripped != current:
			_skeleton.set_bone_name(i, stripped)
			_bone_renames[current] = stripped


# ── animation loading ────────────────────────────────────────────────────
func _load_embedded_character_animations(library: AnimationLibrary) -> void:
	var src_ap: AnimationPlayer = _find_node_of_type(character_root, "AnimationPlayer")
	if src_ap == null:
		print("  embedded: no AnimationPlayer found inside character_root")
		return
	var src_names := src_ap.get_animation_list()
	print("  embedded animations on character: %s" % str(src_names))
	for src_name in src_names:
		var src_anim: Animation = src_ap.get_animation(src_name)
		if src_anim == null:
			continue
		var remap_stats := {"remapped": 0, "skipped": 0}
		var remapped := _remap_animation(src_anim, src_ap, remap_stats)
		var clean_name: String = name_map.get(src_name, src_name.to_lower())
		if not library.has_animation(clean_name):
			library.add_animation(clean_name, remapped)
		print("    %s → %s : remapped %d tracks, skipped %d" %
			[src_name, clean_name, remap_stats.remapped, remap_stats.skipped])
		if remap_stats.skipped > 0 and remap_stats.has("unresolved_samples"):
			var samples = remap_stats["unresolved_samples"]
			if samples.size() > 0:
				print("      unresolved sample paths: %s" % str(samples))


func _load_external_animations(library: AnimationLibrary) -> void:
	var dir := DirAccess.open(animation_directory)
	if dir == null:
		push_warning("  external: cannot open " + animation_directory)
		return
	dir.list_dir_begin()
	var fn := dir.get_next()
	while fn != "":
		if not dir.current_is_dir() and fn.ends_with(".glb"):
			_load_one_external(animation_directory + fn, library)
		fn = dir.get_next()


func _load_one_external(path: String, library: AnimationLibrary) -> void:
	var packed: Resource = load(path)
	if packed == null or not (packed is PackedScene):
		print("    %s : not a PackedScene (skipped)" % path.get_file())
		return
	var instance: Node = (packed as PackedScene).instantiate()
	var src_ap: AnimationPlayer = _find_node_of_type(instance, "AnimationPlayer")
	if src_ap == null or src_ap.get_animation_list().is_empty():
		print("    %s : no AnimationPlayer or empty (skipped)" % path.get_file())
		instance.queue_free()
		return

	var src_name := src_ap.get_animation_list()[0] as String
	var src_anim: Animation = src_ap.get_animation(src_name)
	var remap_stats := {"remapped": 0, "skipped": 0}
	var remapped := _remap_animation(src_anim, src_ap, remap_stats)

	var base := path.get_file().get_basename()
	var clean_name: String = name_map.get(base, base.to_lower())
	library.add_animation(clean_name, remapped)
	print("    %s → %s : remapped %d tracks, skipped %d" %
		[path.get_file(), clean_name, remap_stats.remapped, remap_stats.skipped])
	if remap_stats.skipped > 0 and remap_stats.has("unresolved_samples"):
		var samples = remap_stats["unresolved_samples"]
		if samples.size() > 0:
			print("      unresolved sample paths: %s" % str(samples))

	instance.queue_free()


func _build_bone_lookup() -> void:
	_bone_lookup.clear()
	# Canonical (post-rename) name + every variant a source might produce
	for i in _skeleton.get_bone_count():
		var canonical := _skeleton.get_bone_name(i)
		_add_lookup_keys(canonical, canonical)
	# Old (pre-rename) names also point at the new canonical name —
	# needed for embedded animations whose tracks reference the
	# Sketchfab-suffixed bone names like 'mixamorig_Hips_01'.
	for old in _bone_renames.keys():
		_add_lookup_keys(old, _bone_renames[old])


func _add_lookup_keys(spelling: String, canonical: String) -> void:
	# Don't overwrite an existing entry (first one wins; canonical bones
	# are added first so they take precedence over rename aliases).
	var variants: Array[String] = [
		spelling,
		spelling.replace("_", ""),           # 'mixamorigHips'     (Node3D after validate_node_name)
		spelling.replace("_", ":"),          # 'mixamorig:Hips'    (original Mixamo spelling)
		spelling.to_lower(),
		spelling.replace("_", "").to_lower(),
	]
	for k in variants:
		if not _bone_lookup.has(k):
			_bone_lookup[k] = canonical


func _resolve_bone(raw: String) -> String:
	if raw == "":
		return ""
	if _bone_lookup.has(raw):
		return _bone_lookup[raw]
	# Last-ditch: try with every separator removed
	var stripped := raw.replace("_", "").replace(":", "")
	if _bone_lookup.has(stripped):
		return _bone_lookup[stripped]
	if _bone_lookup.has(stripped.to_lower()):
		return _bone_lookup[stripped.to_lower()]
	return ""


func _remap_animation(src: Animation, src_ap: AnimationPlayer, stats: Dictionary) -> Animation:
	var dup: Animation = src.duplicate(true)
	var skel_path_from_ap: NodePath = target_animation_player.get_path_to(_skeleton)

	var hip_track_indices: Array[int] = []
	var unresolved_samples: Array[String] = []  # for diagnostics

	for i in dup.get_track_count():
		var tt := dup.track_get_type(i)
		if tt != Animation.TYPE_POSITION_3D \
				and tt != Animation.TYPE_ROTATION_3D \
				and tt != Animation.TYPE_SCALE_3D:
			continue

		# Gather every candidate name we can extract from this track,
		# try them all against the lookup, take the first that matches.
		var path := dup.track_get_path(i)
		var resolved := ""

		# Strategy 1: resolve to the actual target node and use its name
		var target := src_ap.get_node_or_null(NodePath(str(path)))
		if target != null:
			resolved = _resolve_bone(target.name)

		# Strategy 2: last subname (skeleton-bone track form)
		if resolved == "" and path.get_subname_count() > 0:
			resolved = _resolve_bone(path.get_subname(path.get_subname_count() - 1))

		# Strategy 3: last name in the node-path part
		if resolved == "" and path.get_name_count() > 0:
			resolved = _resolve_bone(path.get_name(path.get_name_count() - 1))

		# Strategy 4: raw string of the path, last segment
		if resolved == "":
			var s := str(path)
			var slash := s.rfind("/")
			resolved = _resolve_bone(s.substr(slash + 1) if slash >= 0 else s)

		if resolved == "":
			stats.skipped += 1
			if unresolved_samples.size() < 3:
				unresolved_samples.append(str(path))
			continue

		var new_path := NodePath(str(skel_path_from_ap) + ":" + resolved)
		dup.track_set_path(i, new_path)
		stats.remapped += 1

		if tt == Animation.TYPE_POSITION_3D and resolved.ends_with("Hips"):
			hip_track_indices.append(i)

	# Strip horizontal root motion on the hips (controller drives movement)
	for idx in hip_track_indices:
		var key_count := dup.track_get_key_count(idx)
		for k in key_count:
			var v: Vector3 = dup.track_get_key_value(idx, k)
			v.x = 0.0
			v.z = 0.0
			dup.track_set_key_value(idx, k, v)

	stats["unresolved_samples"] = unresolved_samples
	return dup


# ── helpers ──────────────────────────────────────────────────────────────
func _bone_name_from_track(path: NodePath, src_ap: AnimationPlayer) -> String:
	if path.get_subname_count() > 0:
		return path.get_subname(path.get_subname_count() - 1)
	var target := src_ap.get_node_or_null(path)
	if target != null:
		return target.name
	return ""


func _sanitize_bone_name(raw: String) -> String:
	return raw.replace(":", "_")


func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.get_class() == type_name or root.is_class(type_name):
		return root
	for child in root.get_children():
		var found := _find_node_of_type(child, type_name)
		if found != null:
			return found
	return null


func _sample_renames() -> String:
	var keys := _bone_renames.keys()
	if keys.size() == 0:
		return "(none)"
	var k = keys[0]
	return "%s → %s" % [k, _bone_renames[k]]


func _first_n_bones(n: int) -> String:
	var out: Array[String] = []
	var lim: int = mini(n, _skeleton.get_bone_count())
	for i in lim:
		out.append(_skeleton.get_bone_name(i))
	return str(out)


func _dump_tree(node: Node, indent: String) -> void:
	print("%s%s [%s]" % [indent, node.name, node.get_class()])
	for c in node.get_children():
		_dump_tree(c, indent + "  ")

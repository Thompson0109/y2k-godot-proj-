# Y2K Atmosphere Project (Godot 4)

A starter Godot 4 project for an atmospheric, early-2000s style
third-person walker. **Open it and hit F5** — you'll spawn into a
blocked-out street corner at dusk with working third-person controls,
fog, glowing streetlamps, and an ambient audio zone waiting for a clip.

This README assumes you're new to Godot. The setup section is short.
The "How Godot Thinks" section after that is what makes the rest of
the project make sense.

---

## 1. Quick start

1. **Download Godot 4.3+ (Standard)** from [godotengine.org](https://godotengine.org).
   The "Standard" download is GDScript-only — that's what we want. The
   ".NET" build is for C#; you don't need it.
2. Extract this project anywhere on your disk.
3. Open Godot. On the Project Manager, click **Import**, navigate to
   the extracted folder, and pick `project.godot`.
4. Hit **Import & Edit**. The project opens.
5. Press **F5** (or click the ▶ button top-right). When asked to
   choose a main scene, it should already be `scenes/main.tscn`.

You'll see a few cuboid buildings under warm dusk light, with halos
glowing under three streetlamps. WASD walks, Shift sprints, mouse
looks, Escape releases the mouse cursor, mouse wheel zooms.

---

## 2. How Godot Thinks (the part Unity people trip on)

Two ideas, then everything else falls into place.

### Everything is a node, and nodes form a tree

A node is one thing. A camera, a mesh, a light, a script — each is
one node. You build by **nesting** them: a player CharacterBody3D
*contains* its collision shape, its mesh, its audio source, etc., as
children. The whole world is one big tree of these.

You see the tree in the **Scene** dock (top-left). Click a node, its
properties appear in the **Inspector** (right).

### A "scene" is just a saved subtree

A `.tscn` file is a snapshot of a tree of nodes with their property
values. **There is no separate "prefab" concept** — every scene is
both a level and a reusable asset. You can drop one scene into another
as a child. The whole project is just scenes nesting inside scenes.

The current open scene is `scenes/main.tscn`. That's both "the level"
and "the thing that runs when you press play."

### Scripts attach to nodes

Right-click a node, *Attach Script*. The script extends the node's
type (a script on a CharacterBody3D `extends CharacterBody3D`). Inside
it, `self` is the node. Properties marked `@export` show up in the
inspector — that's how you wire up references like "which node is the
camera target".

That's it. Nodes, scenes, scripts.

---

## 3. What's in this project

```
project.godot                  ← input bindings + render settings
scenes/
  main.tscn                    ← the demo scene that opens by default
scripts/
  y2k_atmosphere.gd            ← fog / ambient / tonemap / glow / sun
  light_haze.gd                ← billboard halo with flicker
  camera_rig.gd                ← third-person follow camera
  third_person_controller.gd   ← camera-relative WASD movement
  footstep_audio.gd            ← surface-aware footsteps
  ambient_audio_zone.gd        ← trigger-based mood audio
  simple_wanderer.gd           ← waypoint NPC walker
textures/
  halo.png                     ← soft circular gradient for streetlamps
  grain.png                    ← extra texture you can use for ground variation
audio/                         ← (empty — drop your own clips here)
```

### What each piece is doing right now in `main.tscn`

- **WorldEnvironment** has the atmosphere script and is set to
  `HUMID_DUSK`. It drives fog, ambient, tonemap, glow, color grade,
  and the sun rotation/colour at runtime.
- **Sun** is a `DirectionalLight3D` with shadows enabled. The
  atmosphere script overrides its colour and rotation on `_ready()`.
- **Ground** is a 50×50 plane with a material whose `resource_name`
  is `"concrete"` — that's the hook the footstep system reads.
- **Buildings** is six cuboids of varying height. Each is a
  `StaticBody3D` (so the player collides with them) with a child
  `MeshInstance3D` and `CollisionShape3D`. Grey-box geometry plus the
  right fog reads as "city block" — trust it.
- **Streetlamps** is three lamp posts. Each has a thin pole mesh, an
  `OmniLight3D` near the top, and a `Sprite3D` halo as a child of the
  light. The halo has `light_haze.gd` attached. Lamp 1 has flicker on.
- **AmbientZone** is a 60×30×60 `Area3D` covering the whole street.
  It has `ambient_audio_zone.gd` but no clip assigned — drop a looping
  ambient track into the Clip slot to hear it.
- **Player** is a `CharacterBody3D` in the `"player"` group. It has a
  capsule mesh + collision, an `AudioStreamPlayer3D` for footsteps,
  and a `FootstepAudio` node hooked up.
- **CameraRig** is at player height, has the camera rig script, and
  contains a `SpringArm3D → Camera3D` chain. The spring arm pulls the
  camera in when there's a wall behind the player.

---

## 4. Tuning the look

Click the **WorldEnvironment** node in the scene tree. In the
inspector you'll see all the atmosphere knobs:

- **Preset** — try each one. `HUMID_DUSK` is the default;
  `NIGHT_SODIUM` is the most dramatic; `OVERCAST_GREEN` is the muggy
  bayou look.
- **Use Custom Values** — turn on if you want the preset off and full
  manual control.
- **Render Scale** — 0.7 by default. Slide to 1.0 to see how much of
  the "softness" is coming from the lower internal resolution. Try
  0.55 for a more aggressive era-look.
- **Fog Density / Color** — the biggest single mood lever in the
  project.

Changes apply when you re-run the scene (the script reads them in
`_ready()`).

---

## 5. Adding your own content

### A new building
Right-click the **Buildings** node → **Add Child Node** →
`StaticBody3D`. Add a `MeshInstance3D` and `CollisionShape3D` as its
children. Set both to a `BoxMesh` / `BoxShape3D`. Move and scale.

### A new streetlamp
Easiest: in the scene tree, right-click `Lamp1` → **Duplicate**.
Position the duplicate. Done.

### A new ambient zone
- Right-click the root → Add Child → `Area3D`
- Add a child `CollisionShape3D`, give it a `BoxShape3D` covering the
  area
- Attach `scripts/ambient_audio_zone.gd` to the Area3D
- Drag an audio file into the Clip slot
- Hit play, walk into the area — it cross-fades in

Good free sources for ambient loops: [freesound.org](https://freesound.org),
[zapsplat.com](https://zapsplat.com).
Search "city ambience loop", "wind alley", "cicadas night".

### Footstep sounds
1. Drop footstep clips into `audio/` (3–5 per surface is enough).
2. Click the **FootstepAudio** node under Player.
3. In the inspector, find the **Concrete Clips** array → drag in your
   concrete footsteps.
4. Repeat for Grass / Wood / Metal / Sand if you've added those
   surface materials.

Surface detection works by reading the **Resource Name** of the
material under the player. The ground's material has its name set to
`"concrete"`. To make a grass patch: duplicate that material, change
`resource_name` to `"grass"`, apply it to a new mesh.

### NPC pedestrians
1. Create an empty `Node3D` as a child of the root, name it
   `Waypoints1`.
2. Add 4–6 child `Node3D`s, position them scattered around the area.
3. Add a `CharacterBody3D` (with collision + mesh) at the start
   position, attach `scripts/simple_wanderer.gd`, drag `Waypoints1`
   into the **Waypoint Group Node** slot.
4. Hit play — they walk between the waypoints with random pauses.

Duplicate the NPC a couple times for life. Three pedestrians is
plenty — early-2000s open worlds had sparse streets and that's part
of the mood.

### Time-of-day swapping
Call `apply_atmosphere()` on the WorldEnvironment after changing
`preset`:

```gdscript
var env := get_node("/root/Main/WorldEnvironment")
env.preset = env.MoodPreset.NIGHT_SODIUM
env.apply_atmosphere()
```

Hook this into a timer or to whatever in-game clock you build.

---

## 6. Controls (already mapped)

| Action | Key | Gamepad |
|---|---|---|
| Move forward / back | W / S | Left stick Y |
| Move left / right | A / D | Left stick X |
| Sprint | Shift | B / Circle |
| Jump | Space | A / Cross |
| Interact | E | X / Square |
| Camera look | Mouse | (gamepad right stick — add yourself in input map) |
| Zoom | Mouse wheel | — |
| Release mouse | Esc | — |

To add or change bindings: **Project → Project Settings → Input Map**.

---

## 7. Script reference (one-liners)

| Script | Purpose | Goes on |
|---|---|---|
| `y2k_atmosphere.gd` | Fog/ambient/tonemap/glow/sun setup | a `WorldEnvironment` |
| `light_haze.gd` | Billboard halo with flicker | a `Sprite3D` child of a light |
| `camera_rig.gd` | Third-person follow camera | a `Node3D` containing `SpringArm3D → Camera3D` |
| `third_person_controller.gd` | Camera-relative WASD movement | a `CharacterBody3D` |
| `footstep_audio.gd` | Surface-aware footsteps via raycast | a `Node` child of the player |
| `ambient_audio_zone.gd` | Trigger-based ambient bed | an `Area3D` with a `CollisionShape3D` |
| `simple_wanderer.gd` | Waypoint walker NPC | a `CharacterBody3D` |

Open each script — they're commented and short.

---

## 8. The atmosphere recipe (why this stack works)

The era look is layered. Each piece is cheap; together they sell it:

1. **Fog** does most of the work. It hides geometry edges, unifies
   colours, and gives the world depth without expensive shaders.
2. **Tonemapping + colour adjustments** push everything toward a
   specific mood. Filmic + boosted saturation reads as "consumer
   hardware doing its best."
3. **Render scale 0.7** softens edges in the way TV-CRT-output games
   were soft. Don't underestimate this one.
4. **Sparse warm lights with halos** — the signature look. Streets
   lit by a few pools of colour rather than even illumination.
5. **Ambient audio bed** — half of immersion. The world feels lived-in
   even when nothing is animated, because *you hear it*.
6. **Lagging camera** — the slight delay in catching up to the player
   reads as period-correct hardware constraints, and feels great.
7. **One or two walking figures** — even one breaks the "diorama"
   feeling. Just enough movement to suggest the world continues
   without you.

---

## 9. Troubleshooting

**The mouse won't move the camera.** Click into the game window
first. Press Esc to toggle mouse capture.

**Player falls through the ground.** The `WorldBoundaryShape3D` on
Ground is an infinite plane — if it's not working, replace it with a
thin `BoxShape3D` and lower the player spawn slightly.

**Footsteps don't play.** Drop clips into the Concrete Clips array on
the FootstepAudio node. Make sure the ground material's
`resource_name` is `"concrete"` (lowercase).

**Halo Sprite3Ds look like solid white squares.** The Sprite3D's
`shaded` should be off, `transparent` on. The provided scene sets
this — if you duplicate a lamp, both should carry over.

**Render scale doesn't change anything.** Make sure you're in
Forward+ renderer (set in `project.godot`, already configured). The
Compatibility renderer ignores 3D scaling.

**Buildings have weird lighting on inside faces.** Box meshes don't
have inverted normals — that's fine, you'll usually never see those
faces. If you do, mark them as collision-only and replace the visible
mesh with proper geometry later.

**Scene won't open / errors on import.** Make sure you're on Godot
**4.3 or newer**. Older 4.x versions are missing some properties used
here.

---

## 10. Where to go next

- **Skybox**: under WorldEnvironment, set `background_mode` to `SKY`,
  assign a `Sky` resource with a `ProceduralSkyMaterial` for free
  era-appropriate gradients.
- **More geometry**: install the **CSG** module via Godot's built-in
  CSG nodes (CSGBox3D, etc.) for quick boolean architecture, or
  ProBuilder-style tools via the AssetLib.
- **Vehicles**: static parked cars first. Animated traffic later via
  a wanderer-style script constrained to Y-rails.
- **Reverb**: drop an `Area3D` with an `AudioListener3D` setup, plus
  effects on audio buses (Master bus → add Reverb effect) for free
  indoor/tunnel acoustic shifts.
- **PSX-style vertex jitter**: there are free Godot 4 shader packs on
  GitHub (search "godot psx shader") — drop one in as a per-material
  shader for the full retro effect.
- **Radio system**: instance a couple of `AudioStreamPlayer` nodes
  inside the player with looping music streams. Cycle through them
  with a key bind. Era-authentic tip: bake some heavy compression and
  a gentle high-cut into the loops so they sound like they're coming
  through cheap speakers.

When you've got the project running, post a screenshot and I can help
you tune the specific look you're after.

#!/usr/bin/env python3
"""
Y2K WORLD GENERATOR  -  Master Architect pass
Outputs:
  y2k_world_1024.exr   32-bit float heightmap, values = real metres (import scale 1.0)
  y2k_world_1024.r16   16-bit heightmap fallback for the GUI importer
  world_layout.json    every road tile / building shell / prop with explicit transforms
  preview.png          top-down debug map (for humans, not the engine)

Design grid: 1024 x 1024 m, 1 px = 1 m, vertex_spacing 1.0, single Terrain3D region.
Road module = 2 m (Kenney City Kit). City pad is FLAT so the grid sits perfectly;
elevation lives in Forest / Mountain / Waterfront where roads follow the height field.
"""
import json, math, struct
import numpy as np

N = 1024
H = np.full((N, N), 0.0, dtype=np.float32)   # base city pad height = 0 m (matches player Y=0)
RNG = np.random.default_rng(20002)

# ----- reusable helpers ---------------------------------------------------
def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a + 1e-9), 0.0, 1.0)
    return t * t * (3 - 2 * t)

def fbm(scale, octaves=4, seed=0):
    """cheap value-noise fbm on the full grid, range ~[-1,1]"""
    rng = np.random.default_rng(seed)
    acc = np.zeros((N, N), np.float32); amp = 1.0; norm = 0.0
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    for o in range(octaves):
        s = scale * (2 ** o)
        gw = max(2, int(N / s) + 2)
        grid = rng.standard_normal((gw, gw)).astype(np.float32)
        gx = (xx / s); gy = (yy / s)
        x0 = np.floor(gx).astype(int) % gw; y0 = np.floor(gy).astype(int) % gw
        x1 = (x0 + 1) % gw; y1 = (y0 + 1) % gw
        fx = gx - np.floor(gx); fy = gy - np.floor(gy)
        u = fx * fx * (3 - 2 * fx); v = fy * fy * (3 - 2 * fy)
        n = (grid[y0, x0] * (1 - u) * (1 - v) + grid[y0, x1] * u * (1 - v)
             + grid[y1, x0] * (1 - u) * v + grid[y1, x1] * u * v)
        acc += n * amp; norm += amp; amp *= 0.5
    return acc / norm

YY, XX = np.mgrid[0:N, 0:N].astype(np.float32)   # XX = world X, YY = world Z

# ====== ZONE TABLE (single source of truth, shared with the builder) =======
ZONES = {
    "urban":     {"x": [120, 360], "z": [80, 340]},
    "suburb":    {"x": [400, 648], "z": [80, 332]},
    "forest":    {"x": [96, 500],  "z": [372, 772]},
    "mountain":  {"x": [556, 992], "z": [392, 932]},
    "waterfront":{"x": [0, 1024],  "z": [900, 1024]},
}

# ---------- MOUNTAIN: ridge + switchback bench carve -----------------------
mtn_cx, mtn_cz = 786.0, 690.0
mtn_peak = 110.0
d = np.sqrt((XX - mtn_cx) ** 2 + (YY - mtn_cz) ** 2)
ridge = (1.0 - smoothstep(40, 300, d))                 # radial dome 0..1
ridge = ridge ** 1.4
ridge_noise = (np.abs(fbm(26, 5, seed=7)))             # sharp ridged detail
mtn_field = ridge * (mtn_peak + ridge_noise * 40.0)

# switchback centreline: zig-zag climbing the west face of the mountain toward peak
def switchback_points():
    pts = []          # (x, z, design_height)
    legs = 6
    z_lo, z_hi = 470.0, 880.0
    x_lo, x_hi = 600.0, 940.0
    for i in range(legs + 1):
        t = i / legs
        x = x_lo + (x_hi - x_lo) * t
        z = z_hi if i % 2 == 0 else z_lo
        h = 6.0 + (mtn_peak - 20.0) * t
        pts.append((x, z, h))
    # densify the polyline
    dense = []
    for a, b in zip(pts, pts[1:]):
        steps = int(math.hypot(b[0] - a[0], b[1] - a[1]) / 4.0)
        for s in range(steps):
            f = s / steps
            dense.append((a[0] + (b[0] - a[0]) * f,
                          a[1] + (b[1] - a[1]) * f,
                          a[2] + (b[2] - a[2]) * f))
    dense.append(pts[-1])
    return dense

mtn_path = switchback_points()

# blend mountain field into base
mtn_mask = smoothstep(0, 60, d) * 0 + ridge   # use ridge as the blend weight
H = H * (1 - np.clip(ridge, 0, 1)) + (0.0 + mtn_field) * np.clip(ridge, 0, 1)

# ---------- FOREST: rolling hills + a graded winding valley ----------------
fx0, fx1 = ZONES["forest"]["x"]; fz0, fz1 = ZONES["forest"]["z"]
forest_mask = (smoothstep(fx0 - 30, fx0 + 30, XX) * (1 - smoothstep(fx1 - 30, fx1 + 30, XX)) *
               smoothstep(fz0 - 30, fz0 + 30, YY) * (1 - smoothstep(fz1 - 30, fz1 + 30, YY)))
forest_hills = (fbm(70, 4, seed=3) * 0.5 + 0.5) * 30.0 + fbm(22, 3, seed=4) * 6.0
H = H + forest_mask * forest_hills

# forest winding road: sine path north->south through the valley
def forest_path():
    pts = []
    z0, z1 = 360.0, 470.0          # from city edge down to mountain trailhead start
    for i in range(80):
        t = i / 79.0
        z = z0 + (z1 - 360.0 + 320.0) * t   # 360 -> ~ 470+? keep within forest
        z = 360.0 + (770.0 - 360.0) * t
        x = 300.0 + math.sin(t * math.pi * 2.4) * 120.0
        pts.append((x, z))
    return pts
fpath = forest_path()

# ---------- WATERFRONT: south beach ramp into water (water plane y=0) ------
wz0 = ZONES["waterfront"]["z"][0]
beach = smoothstep(wz0, N - 1, YY)            # 0 inland -> 1 at south edge
H = H * (1 - beach) + (-6.0) * beach
# little promenade shelf at the city's south approach kept at +1.5 handled by road Y

# ---------- SUBURB: very gentle roll so it reads warm/nostalgic, not flat --
sx0, sx1 = ZONES["suburb"]["x"]; sz0, sz1 = ZONES["suburb"]["z"]
sub_mask = (smoothstep(sx0 - 20, sx0 + 20, XX) * (1 - smoothstep(sx1 - 20, sx1 + 20, XX)) *
            smoothstep(sz0 - 20, sz0 + 20, YY) * (1 - smoothstep(sz1 - 20, sz1 + 20, YY)))
H = H + sub_mask * (fbm(90, 2, seed=9) * 2.0)

# ---------- CARVE road corridors flat along forest + mountain paths --------
def carve(path_xyz_or_xy, width, get_h):
    half = width / 2.0
    for p in path_xyz_or_xy:
        x = p[0]; z = p[1]
        h = get_h(p)
        x0 = max(0, int(x - half - 4)); x1 = min(N, int(x + half + 4))
        z0 = max(0, int(z - half - 4)); z1 = min(N, int(z + half + 4))
        sub_x = XX[z0:z1, x0:x1]; sub_z = YY[z0:z1, x0:x1]
        dd = np.sqrt((sub_x - x) ** 2 + (sub_z - z) ** 2)
        w = 1.0 - smoothstep(half, half + 6, dd)
        H[z0:z1, x0:x1] = H[z0:z1, x0:x1] * (1 - w) + h * w

# ---------- NO ROAD CARVING ------------------------------------------------
# Roads are now drawn entirely with the Road Generator tool and DRAPE the
# surface (flatten-geo OFF on the mountain), so we deliberately do NOT cut
# corridors into the heightmap. Mountain stays a clean natural form.
# (Previous carve() calls intentionally removed.)

# clamp & smooth a touch
H = H.astype(np.float32)

# ============ ROAD / BUILDING / PROP PLACEMENT (explicit transforms) =======
objects = []   # {type, glb?, prim?, pos:[x,y,z], yaw, scale:[x,y,z], mat?}
TILE = 2.0     # road module
ROAD = "res://3rdPartyAssets/GLB format/road-asphalt-straight.glb"
ROAD_C = "res://3rdPartyAssets/GLB format/road-asphalt-corner.glb"
ROAD_X = "res://3rdPartyAssets/GLB format/road-asphalt-center.glb"
DIRT = "res://3rdPartyAssets/GLB format/road-dirt-straight.glb"
DIRT_C = "res://3rdPartyAssets/GLB format/road-dirt-corner.glb"
LAMP = "res://3rdPartyAssets/GLB format/detail-light-single.glb"
TREE_P = "res://3rdPartyAssets/GLB format/tree-pine-large.glb"
TREE_L = "res://3rdPartyAssets/GLB format/tree-large.glb"
SHRUB = "res://3rdPartyAssets/GLB format/tree-shrub.glb"
TRUCK = "res://3rdPartyAssets/GLB format/truck-grey.glb"
BENCH = "res://3rdPartyAssets/GLB format/detail-bench.glb"

def hsample(x, z):
    xi = int(np.clip(x, 0, N - 1)); zi = int(np.clip(z, 0, N - 1))
    return float(H[zi, xi])

def road_run(x0, z0, x1, z1, glb=ROAD, y=None):
    """lay 2 m road tiles along an axis-aligned run; yaw from direction"""
    dx, dz = x1 - x0, z1 - z0
    length = math.hypot(dx, dz)
    n = max(1, int(round(length / TILE)))
    yaw = 0.0 if abs(dx) >= abs(dz) else 90.0
    for i in range(n + 1):
        f = i / n
        x = x0 + dx * f; z = z0 + dz * f
        yy = y if y is not None else hsample(x, z)
        objects.append({"type": "road", "glb": glb, "pos": [round(x, 2), round(yy, 2), round(z, 2)],
                        "yaw": yaw, "scale": [1, 1, 1]})

def building(x, z, w, h, dpth, mat, y=0.0):
    """PS2 box shell. w,h,dpth in metres. origin at base."""
    objects.append({"type": "building", "prim": "box",
                    "pos": [round(x, 2), round(y, 2), round(z, 2)],
                    "yaw": 0.0, "scale": [w, h, dpth], "mat": mat})

def prop(glb, x, z, yaw=0.0, s=1.0, y=None):
    yy = y if y is not None else hsample(x, z)
    objects.append({"type": "prop", "glb": glb, "pos": [round(x, 2), round(yy, 2), round(z, 2)],
                    "yaw": round(yaw, 1), "scale": [s, s, s]})

# ---- URBAN CORE : tight grid, long straight arterials, blocky towers ------
ux0, ux1 = ZONES["urban"]["x"]; uz0, uz1 = ZONES["urban"]["z"]
BLOCK = 40           # block pitch (cramped, mid-2000s density)
city_y = 0.0
# avenues (X-running) and streets (Z-running)
for z in range(uz0, uz1 + 1, BLOCK):
    road_run(ux0, z, ux1, z, ROAD, y=city_y)
for x in range(ux0, ux1 + 1, BLOCK):
    road_run(x, uz0, x, uz1, ROAD, y=city_y)
# towers inside each block, footprint repetitive & rectangular
mats = ["city_a", "city_b", "city_c"]
mi = 0
for bz in range(uz0, uz1, BLOCK):
    for bx in range(ux0, ux1, BLOCK):
        cx, cz = bx + BLOCK / 2, bz + BLOCK / 2
        # 1-2 towers per block
        for k in range(RNG.integers(1, 3)):
            w = float(RNG.choice([10, 12, 14])); dp = float(RNG.choice([10, 12, 14]))
            ht = float(RNG.choice([18, 24, 30, 40, 48]))
            ox = (RNG.random() - 0.5) * 10; oz = (RNG.random() - 0.5) * 10
            building(cx + ox, cz + oz, w, ht, dp, mats[mi % 3], y=city_y)
            mi += 1
# streetlights down the central avenue
for x in range(ux0, ux1 + 1, 24):
    prop(LAMP, x, (uz0 + uz1) / 2 + 6, yaw=0, s=1.0, y=city_y)
# a couple of parked trucks for scale
for _ in range(8):
    prop(TRUCK, RNG.uniform(ux0, ux1), RNG.uniform(uz0, uz1), yaw=RNG.uniform(0, 360), s=1.0, y=city_y)

# ---- SUBURB : low density, cul-de-sac loops, warm -------------------------
def cul_de_sac(cx, cz, r=18):
    seg = 16
    for i in range(seg):
        a0 = i / seg * math.tau; a1 = (i + 1) / seg * math.tau
        x = cx + math.cos(a0) * r; z = cz + math.sin(a0) * r
        x2 = cx + math.cos(a1) * r; z2 = cz + math.sin(a1) * r
        road_run(x, z, x2, z2, DIRT, y=hsample(cx, cz))
    # houses ringing the loop
    for i in range(8):
        a = i / 8 * math.tau
        hx = cx + math.cos(a) * (r + 9); hz = cz + math.sin(a) * (r + 9)
        building(hx, hz, RNG.uniform(7, 9), RNG.uniform(4, 6), RNG.uniform(7, 9),
                 "suburb", y=hsample(hx, hz))
        prop(RNG.choice([TREE_L, SHRUB]), hx + 4, hz + 4, yaw=RNG.uniform(0, 360),
             s=RNG.uniform(0.8, 1.3))

# collector road from city east edge into suburb
road_run(ux1, (uz0 + uz1) / 2, sx0 + 20, (uz0 + uz1) / 2, DIRT)
sub_centres = [(sx0 + 60, sz0 + 70), (sx0 + 150, sz0 + 60),
               (sx0 + 70, sz0 + 170), (sx0 + 170, sz0 + 175)]
for (cx, cz) in sub_centres:
    # stub from collector
    road_run(cx, (uz0 + uz1) / 2, cx, cz, DIRT)
    cul_de_sac(cx, cz)

# ---- FOREST PASS : winding road + sightline-blocking hero tree clusters ---
for i in range(len(fpath) - 1):
    (x0, z0) = fpath[i]; (x1, z1) = fpath[i + 1]
    road_run(x0, z0, x1, z1, DIRT)
# hero trees hugging the road to break long sightlines (dense fill = Terrain3D instancer)
for (x, z) in fpath[::2]:
    for side in (-1, 1):
        ox = side * RNG.uniform(8, 16); oz = RNG.uniform(-6, 6)
        prop(RNG.choice([TREE_P, TREE_L]), x + ox, z + oz,
             yaw=RNG.uniform(0, 360), s=RNG.uniform(1.0, 1.8))

# ---- MOUNTAIN CIRCUIT : switchback road on the carved benches -------------
for i in range(len(mtn_path) - 1):
    (x0, z0, _) = mtn_path[i]; (x1, z1, _) = mtn_path[i + 1]
    road_run(x0, z0, x1, z1, DIRT)
# guard "rocks"/pines on the outer edge of each bench
for (x, z, h) in mtn_path[::3]:
    prop(TREE_P, x + RNG.uniform(-10, 10), z + RNG.uniform(-10, 10),
         yaw=RNG.uniform(0, 360), s=RNG.uniform(1.0, 1.6), y=h)

# ---- CONNECTORS : bridge every zone into one drivable loop ----------------
# forest exit -> mountain trailhead
fex, fez = fpath[-1]
mtx, mtz, _ = mtn_path[0]
road_run(fex, fez, mtx, fez, DIRT)          # east leg
road_run(mtx, fez, mtx, mtz, DIRT)          # south leg into trailhead
# mountain base -> waterfront (close the loop south)
mbx, mbz, _ = mtn_path[0]
road_run(mbx, mbz, mbx, 894, DIRT)
road_run(mbx, 894, 480, 894, ROAD)          # coastal road back toward city spur

# ---- WATERFRONT : promenade strip + benches facing the horizon ------------
prom_z = ZONES["waterfront"]["z"][0] - 6
road_run(ux0, prom_z, ux1 + 120, prom_z, ROAD, y=0.5)
# connector from city south edge to promenade
road_run((ux0 + ux1) / 2, uz1, (ux0 + ux1) / 2, prom_z, ROAD)
for x in range(int(ux0), int(ux1 + 120), 18):
    prop(BENCH, x, prom_z + 4, yaw=180, s=1.0, y=0.5)
    if x % 36 == 0:
        prop(LAMP, x, prom_z - 2, yaw=0, s=1.0, y=0.5)

# ============ WRITE HEIGHTMAPS ============================================
# EXR (float metres) -- primary, import scale 1.0
try:
    import OpenEXR, Imath  # noqa
    HAVE_EXR = True
except Exception:
    HAVE_EXR = False

def write_exr(path, arr):
    import OpenEXR, Imath
    hdr = OpenEXR.Header(N, N)
    hdr['channels'] = {'R': Imath.Channel(Imath.PixelType(Imath.PixelType.FLOAT))}
    out = OpenEXR.OutputFile(path, hdr)
    out.writePixels({'R': arr.astype(np.float32).tobytes()})
    out.close()

if HAVE_EXR:
    write_exr("y2k_world_kit/y2k_world_1024.exr", H)
else:
    # fallback: write EXR via imageio if available
    try:
        import imageio.v3 as iio
        iio.imwrite("y2k_world_kit/y2k_world_1024.exr", H.astype(np.float32))
        HAVE_EXR = True
    except Exception:
        HAVE_EXR = False

# r16 fallback (normalised to known min/max, documented for the GUI importer)
HMIN, HMAX = -8.0, 160.0
norm = np.clip((H - HMIN) / (HMAX - HMIN), 0, 1)
u16 = (norm * 65535.0).astype('<u2')
u16.tofile("y2k_world_kit/y2k_world_1024.r16")

# ============ WRITE LAYOUT JSON ===========================================
layout = {
    "meta": {"world_size": N, "vertex_spacing": 1.0, "tile": TILE,
             "height_min": HMIN, "height_max": HMAX,
             "exr_scale": 1.0, "r16_scale": HMAX - HMIN, "r16_offset": HMIN},
    "zones": ZONES,
    "objects": objects,
}
with open("y2k_world_kit/world_layout.json", "w") as f:
    json.dump(layout, f)

# ============ PREVIEW PNG (humans only) ===================================
try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, ax = plt.subplots(figsize=(9, 9))
    ax.imshow(H, origin="upper", cmap="terrain")
    cols = {"road": "#222", "building": "#d33", "prop": "#0a0"}
    for o in objects:
        x, y, z = o["pos"]
        ax.plot(x, z, ".", ms=2.2, color=cols.get(o["type"], "#fff"))
    for name, zb in ZONES.items():
        ax.add_patch(plt.Rectangle((zb["x"][0], zb["z"][0]),
                     zb["x"][1] - zb["x"][0], zb["z"][1] - zb["z"][0],
                     fill=False, ec="white", lw=1.2))
        ax.text(zb["x"][0] + 4, zb["z"][0] + 18, name.upper(), color="white", fontsize=8)
    ax.set_title("Y2K World - master block-out (red=buildings, green=props, black=road)")
    ax.set_xlim(0, N); ax.set_ylim(N, 0)
    fig.savefig("y2k_world_kit/preview.png", dpi=110, bbox_inches="tight")
except Exception as e:
    print("preview skipped:", e)

# ============ STATS =======================================================
n_road = sum(1 for o in objects if o["type"] == "road")
n_bld = sum(1 for o in objects if o["type"] == "building")
n_prop = sum(1 for o in objects if o["type"] == "prop")
print(f"EXR written: {HAVE_EXR}")
print(f"height range: {H.min():.1f} .. {H.max():.1f} m  (import min/max {HMIN}/{HMAX})")
print(f"objects: {len(objects)}  roads={n_road} buildings={n_bld} props={n_prop}")

# ============ ROAD CENTRELINE EXPORT (for Godot Road Generator) ============
# Emits road_paths.tscn with Path3D + Curve3D guides the road tool snaps to,
# plus paths.json with the sparse RoadPoint control coordinates for the doc.
def _curve_subres(cid, pts):
    flat = []
    for (x, y, z) in pts:
        flat += [0,0,0, 0,0,0, round(x,2), round(y,2), round(z,2)]  # in,out handles=0
    tilts = ",".join("0" for _ in pts)
    arr = ",".join(str(v) for v in flat)
    return (f'[sub_resource type="Curve3D" id="{cid}"]\n'
            f'_data = {{\n"points": PackedVector3Array({arr}),\n'
            f'"tilts": PackedFloat32Array({tilts})\n}}\npoint_count = {len(pts)}\n\n')

# forest: downsample to inflection control points (~9)
forest_ctrl = [(x, 2.0 + 4.0*(i/len(fpath)), z) for i,(x,z) in enumerate(fpath)][::10]
forest_ctrl.append((fpath[-1][0], 6.0, fpath[-1][1]))
# mountain: the switchback corners are the natural RoadPoints
mtn_corners = []
legs = 6; z_lo, z_hi = 470.0, 880.0; x_lo, x_hi = 600.0, 940.0
for i in range(legs+1):
    t = i/legs
    x = x_lo + (x_hi-x_lo)*t
    z = z_hi if i % 2 == 0 else z_lo
    h = 6.0 + (110.0-20.0)*t
    mtn_corners.append((x, h, z))
# connectors: forest exit -> mtn trailhead ; mtn base -> waterfront
conn = [(fpath[-1][0], 6.0, fpath[-1][1]), (mtn_corners[0][0], 6.0, fpath[-1][1]),
        (mtn_corners[0][0], mtn_corners[0][1], mtn_corners[0][2])]
conn2 = [(mtn_corners[0][0], mtn_corners[0][1], mtn_corners[0][2]),
         (mtn_corners[0][0], 0.5, 894.0), (480.0, 0.5, 894.0)]

tscn = '[gd_scene format=3 uid="uid://y2kroadpaths01"]\n\n'
# collect every road centreline as (node_name, [points])
guides = []
guides.append(("Forest_Path", forest_ctrl))
guides.append(("Mountain_Switchback", mtn_corners))
guides.append(("Connector_ForestMtn", conn))
guides.append(("Connector_MtnWater", conn2))
# --- city grid: avenues (X-running) + streets (Z-running), flat y=0 ---
uxa, uxb = ZONES["urban"]["x"]; uza, uzb = ZONES["urban"]["z"]
ai = 0
for z in range(uza, uzb + 1, 40):
    guides.append((f"City_Ave_{ai}", [(uxa, 0.0, z), (uxb, 0.0, z)])); ai += 1
si = 0
for x in range(uxa, uxb + 1, 40):
    guides.append((f"City_St_{si}", [(x, 0.0, uza), (x, 0.0, uzb)])); si += 1
# --- suburb: collector + stubs + cul-de-sac loops ---
mid = (uza + uzb) / 2
guides.append(("Sub_Collector", [(uxb, 0.0, mid), (sx0 + 20, 0.0, mid)]))
for ci, (cx, cz) in enumerate(sub_centres):
    guides.append((f"Sub_Stub_{ci}", [(cx, 0.0, mid), (cx, 0.0, cz)]))
    loop = []
    for k in range(17):
        a = k / 16 * math.tau
        loop.append((cx + math.cos(a) * 18, 0.0, cz + math.sin(a) * 18))
    guides.append((f"Sub_Loop_{ci}", loop))

cid = 0
node_block = '[node name="RoadPaths" type="Node3D"]\n\n'
for nm, pts in guides:
    sid = f"Curve3D_{cid}"; cid += 1
    tscn += _curve_subres(sid, pts)
    node_block += f'[node name="{nm}" type="Path3D" parent="."]\ncurve = SubResource("{sid}")\n\n'
tscn += node_block
with open("y2k_world_kit/road_paths.tscn", "w") as f:
    f.write(tscn)

paths_tbl = {"forest_control": [[round(p[0],1),round(p[1],1),round(p[2],1)] for p in forest_ctrl],
             "mountain_corners": [[round(p[0],1),round(p[1],1),round(p[2],1)] for p in mtn_corners],
             "connector_forest_mtn": [[round(p[0],1),round(p[1],1),round(p[2],1)] for p in conn],
             "connector_mtn_water": [[round(p[0],1),round(p[1],1),round(p[2],1)] for p in conn2]}
with open("y2k_world_kit/paths.json","w") as f:
    json.dump(paths_tbl, f, indent=1)
print("road_paths.tscn written:", len(forest_ctrl),"forest pts,",len(mtn_corners),"mtn corners")

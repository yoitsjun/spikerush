# Rotoscoping Kaien's Tsunami against the owner's reference video, in Blender.
# Everything is built in Roblox space (Y up, -Z forward) under the empty RBX (turned +90 deg on X),
# and posed with the same maths as AnimationController.poseModel, so a match here is a match in game.
import bpy, json, math, os
import numpy as np
from mathutils import Matrix, Vector, Quaternion

# (a working folder holding refvid/c20, the reference video's 20 fps crops, which are not in the repo)
ROOT = os.environ.get("ROTO_ROOT", os.path.dirname(os.path.abspath(__file__)))
REF = os.path.join(ROOT, "refvid", "c20")
OUT = os.path.join(ROOT, "roto")
W, H = 427, 189

PARTS = {"RightUpperLeg": [0.9928, 1.3629, 0.9727], "LeftLowerArm": [1.0011, 1.1175, 1.0019], "RightUpperArm": [1.0011, 1.2416, 1.0019], "Head": [1.159, 1.182, 1.1606], "LowerTorso": [1.9914, 0.4007, 1.004], "RightHand": [0.9843, 0.3158, 1.0283], "UpperTorso": [1.9432, 1.698, 1.004], "LeftUpperArm": [1.0011, 1.2416, 1.0019], "RightLowerArm": [1.0011, 1.1175, 1.0019], "LeftHand": [0.9843, 0.3158, 1.0283], "RightFoot": [1.0089, 0.312, 1.0011], "LeftFoot": [1.0089, 0.312, 1.0011], "RightLowerLeg": [0.9928, 1.3007, 0.9728], "LeftUpperLeg": [0.9928, 1.3629, 0.9727], "LeftLowerLeg": [0.9928, 1.3007, 0.9728]}
# (part0, part1, c0 offset, c1 offset): Kaien's AnimationConstraints, all pure offsets
JOINTS = [
    ("HumanoidRootPart", "LowerTorso", (0, -1, 0), (0, -0.2002, 0)),
    ("LowerTorso", "UpperTorso", (0, 0.2003, 0), (0, -0.849, 0)),
    ("UpperTorso", "Head", (0, 0.849, 0), (0, -0.5758, 0)),
    ("UpperTorso", "LeftUpperArm", (-0.9716, 0.5975, 0), (0.5005, 0.4189, 0)),
    ("UpperTorso", "RightUpperArm", (0.9716, 0.5975, 0), (-0.5005, 0.4189, 0)),
    ("LeftUpperArm", "LeftLowerArm", (0, -0.3549, 0), (0, 0.2748, 0)),
    ("RightUpperArm", "RightLowerArm", (0, -0.355, 0), (0, 0.2747, 0)),
    ("LeftLowerArm", "LeftHand", (0, -0.5322, 0), (0, 0.1316, 0)),
    ("RightLowerArm", "RightHand", (0, -0.5322, 0), (0, 0.1316, 0)),
    ("LowerTorso", "LeftUpperLeg", (-0.4979, -0.2002, 0), (0, 0.4714, 0)),
    ("LowerTorso", "RightUpperLeg", (0.4979, -0.2002, 0), (0, 0.4714, 0)),
    ("LeftUpperLeg", "LeftLowerLeg", (0, -0.4493, 0), (0, 0.4132, 0)),
    ("RightUpperLeg", "RightLowerLeg", (0, -0.4492, 0), (0, 0.4134, 0)),
    ("LeftLowerLeg", "LeftFoot", (0, -0.5965, 0), (0, 0.106, 0)),
    ("RightLowerLeg", "RightFoot", (0, -0.5965, 0), (0, 0.106, 0)),
]
JOINT_FOR_PART = {"LowerTorso": "Root", "UpperTorso": "Waist", "Head": "Neck", "LeftUpperArm": "LeftShoulder", "LeftLowerArm": "LeftElbow", "LeftHand": "LeftWrist", "RightUpperArm": "RightShoulder", "RightLowerArm": "RightElbow", "RightHand": "RightWrist", "LeftUpperLeg": "LeftHip", "LeftLowerLeg": "LeftKnee", "LeftFoot": "LeftAnkle", "RightUpperLeg": "RightHip", "RightLowerLeg": "RightKnee", "RightFoot": "RightAnkle"}
# the reference dummy's face colours: F red, B teal, L yellow, R green, U blue, D orange
FACE = {"F": (0.85, 0.1, 0.05), "B": (0.1, 0.65, 0.7), "L": (0.95, 0.8, 0.05), "R": (0.1, 0.5, 0.1), "U": (0.1, 0.3, 0.8), "D": (0.95, 0.5, 0.05)}


def angles(rx, ry, rz):  # CFrame.Angles (radians): Rx * Ry * Rz
    return Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rz, 4, "Z")


def deg(a):
    return angles(math.radians(a[0]), math.radians(a[1]), math.radians(a[2]))


def look_at(pos, at, roll=0.0):  # CFrame.lookAt(pos, at) * CFrame.Angles(0, 0, rad(roll))
    pos, at = Vector(pos), Vector(at)
    look = (at - pos).normalized()
    right = look.cross(Vector((0, 1, 0)))
    if right.length < 1e-6:
        right = Vector((1, 0, 0))
    right.normalize()
    up = right.cross(look)
    m = Matrix.Identity(4)
    m.col[0][:3] = right
    m.col[1][:3] = up
    m.col[2][:3] = -look
    m.col[3][:3] = pos
    return m @ angles(0, 0, math.radians(roll))


def mat(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


def build():
    for o in list(bpy.data.objects):
        if o.name.startswith("RX_") or o.name == "RBX":
            bpy.data.objects.remove(o, do_unlink=True)
    rbx = bpy.data.objects.new("RBX", None)
    bpy.context.scene.collection.objects.link(rbx)
    rbx.rotation_euler = (math.pi / 2, 0, 0)
    mats = {}
    for k, c in FACE.items():
        m = mat("RX_" + k)
        m.diffuse_color = (*c, 1)
        mats[k] = m

    def box(name, size, colors=None, color=None):
        me = bpy.data.meshes.new(name)
        v = [(x, y, z) for x in (-0.5, 0.5) for y in (-0.5, 0.5) for z in (-0.5, 0.5)]
        idx = lambda x, y, z: (x > 0) * 4 + (y > 0) * 2 + (z > 0)
        faces = {
            "R": [idx(1, -1, -1), idx(1, 1, -1), idx(1, 1, 1), idx(1, -1, 1)],
            "L": [idx(-1, -1, -1), idx(-1, -1, 1), idx(-1, 1, 1), idx(-1, 1, -1)],
            "U": [idx(-1, 1, -1), idx(-1, 1, 1), idx(1, 1, 1), idx(1, 1, -1)],
            "D": [idx(-1, -1, -1), idx(1, -1, -1), idx(1, -1, 1), idx(-1, -1, 1)],
            "B": [idx(-1, -1, 1), idx(1, -1, 1), idx(1, 1, 1), idx(-1, 1, 1)],
            "F": [idx(-1, -1, -1), idx(-1, 1, -1), idx(1, 1, -1), idx(1, -1, -1)],
        }
        keys = list(faces)
        me.from_pydata(v, [], [faces[k] for k in keys])
        if colors:
            for k in keys:
                me.materials.append(mats[k])
            for i, p in enumerate(me.polygons):
                p.material_index = i
        else:
            m = mat("RX_c_" + name)
            m.diffuse_color = (*color, 1)
            me.materials.append(m)
        ob = bpy.data.objects.new("RX_" + name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.parent = rbx
        ob["size"] = list(size)
        return ob

    for n, s in PARTS.items():
        box(n, s, colors=True)
    # the arena's net (z = 0), as StoryCutscene builds it, and the floor
    def place(name, size, pos, color):
        ob = box(name, size, color=color)
        ob.matrix_basis = Matrix.Translation(pos) @ Matrix.Diagonal((*size, 1))
    place("Floor", (80, 1, 100), (0, -0.5, 0), (0.05, 0.08, 0.1))
    # (the owner: "net is way too small in comparison to the video ... make it way longer")
    place("Court", (28, 0.06, 40), (0, 0.01, 0), (0.25, 0.12, 0.06))
    # (the real court's net: ArenaBuilder.buildNet, 4.6 studs/m)
    place("Tape", (45.4, 0.34, 0.14), (0, 11.01, 0), (0.9, 0.9, 0.75))
    place("Band", (45.4, 0.16, 0.1), (0, 6.66, 0), (0.1, 0.1, 0.1))
    for i in range(1, 5):
        place("NetH%d" % i, (45.4, 0.05, 0.05), (0, 6.58 + i * 0.92, 0), (0.08, 0.08, 0.08))
    for i in range(0, 29):
        place("NetV%d" % i, (0.05, 4.25, 0.05), (-22.7 + i * 45.4 / 28, 8.88, 0), (0.08, 0.08, 0.08))
    for x in (-23.6, 23.6):
        place("Post%d" % (x > 0), (0.5, 8.6, 0.5), (x, 4.3, 0), (0.8, 0.8, 0.85))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.95, segments=24, ring_count=12)
    ball = bpy.context.active_object
    ball.name = "RX_Ball"
    ball.parent = rbx
    bm = mat("RX_c_Ball")
    bm.diffuse_color = (0.95, 0.85, 0.2, 1)
    ball.data.materials.append(bm)
    cd = bpy.data.cameras.new("RX_Cam")
    cd.sensor_fit = "VERTICAL"
    cam = bpy.data.objects.new("RX_Cam", cd)
    bpy.context.scene.collection.objects.link(cam)
    cam.parent = rbx
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
    try:
        sc.render.engine = "BLENDER_WORKBENCH"
    except TypeError:
        pass
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"


# ---- the keys, and evaluating them at a time t (the same maths StoryCutscene will run) ----
def catmull(p0, p1, p2, p3, u):
    u2, u3 = u * u, u * u * u
    return [0.5 * ((2 * b) + (-a + c) * u + (2 * a - 5 * b + 4 * c - d) * u2 + (-a + 3 * b - 3 * c + d) * u3) for a, b, c, d in zip(p0, p1, p2, p3)]


def seg(keys, t):
    # (the segment from key i to i+1, and how far along; a key marked "cut" is jumped to, not eased into)
    if t <= keys[0]["t"]:
        return 0, 0.0
    for i in range(len(keys) - 1):
        if t < keys[i + 1]["t"]:
            if keys[i + 1].get("cut"):
                return i, 0.0
            return i, (t - keys[i]["t"]) / (keys[i + 1]["t"] - keys[i]["t"])
    return len(keys) - 1, 0.0


def spline(keys, field, t):
    i, u = seg(keys, t)
    n = len(keys)
    k = lambda j: keys[max(0, min(n - 1, j))][field]
    if i >= n - 1 or u == 0.0:
        return list(k(i))
    a = k(i) if keys[i].get("cut") or i == 0 else k(i - 1)
    d = k(i + 1) if (i + 2 >= n or keys[i + 2].get("cut")) else k(i + 2)
    return catmull(a, k(i), k(i + 1), d, u)


def lin(keys, field, t, default=0.0):
    i, u = seg(keys, t)
    a = keys[i].get(field, default)
    b = keys[min(i + 1, len(keys) - 1)].get(field, default)
    if isinstance(a, list):
        return [x + (y - x) * u for x, y in zip(a, b)]
    return a + (b - a) * u


def qof(a):
    return deg(a).to_quaternion()


def joints_at(keys, t):
    i, u = seg(keys, t)
    a = keys[i]["j"]
    b = keys[min(i + 1, len(keys) - 1)]["j"]
    out = {}
    for name in set(a) | set(b):
        qa = qof(a.get(name, [0, 0, 0]))
        qb = qof(b.get(name, [0, 0, 0]))
        out[name] = qa.slerp(qb, u).to_matrix().to_4x4()
    return out


def root_at(keys, t):
    p = spline(keys, "p", t)
    i, u = seg(keys, t)
    qa = qof(keys[i]["r"])
    qb = qof(keys[min(i + 1, len(keys) - 1)]["r"])
    return Matrix.Translation(p) @ qa.slerp(qb, u).to_matrix().to_4x4()


def pose(root, joints):
    world = {"HumanoidRootPart": root}
    for p0, p1, c0, c1 in JOINTS:
        rot = joints.get(JOINT_FOR_PART[p1], Matrix.Identity(4))
        world[p1] = world[p0] @ Matrix.Translation(c0) @ rot @ Matrix.Translation(c1).inverted()
    for n, m in world.items():
        ob = bpy.data.objects.get("RX_" + n)
        if ob:
            ob.matrix_basis = m @ Matrix.Diagonal((*ob["size"], 1))
    return world


def state(K, t):
    world = pose(root_at(K["pose"], t), joints_at(K["pose"], t))
    c = K["cam"]
    cam = bpy.data.objects["RX_Cam"]
    cam.matrix_basis = look_at(spline(c, "pos", t), spline(c, "look", t), lin(c, "roll", t))
    cam.data.angle_y = math.radians(lin(c, "fov", t, 70))
    b = K.get("ball")
    ball = bpy.data.objects["RX_Ball"]
    if b:
        if "hand" in b[seg(b, t)[0]]:  # (the ball riding his hand, as `hand` studs above it)
            bk = b[seg(b, t)[0]]
            hd = world["RightHand"] @ Vector((0, -float(bk["hand"]), float(bk.get("front", 0))))
            ball.matrix_basis = Matrix.Translation(hd)
        else:
            ball.matrix_basis = Matrix.Translation(spline(b, "pos", t))


def load(path):
    im = bpy.data.images.load(path, check_existing=False)
    if tuple(im.size) != (W, H):
        im.scale(W, H)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)
    bpy.data.images.remove(im)
    return a


def sheet(ns, out_name, cols=2, keys_file="keys.json"):
    K = json.load(open(os.path.join(OUT, keys_file)))
    tiles = []
    tmp = os.path.join(OUT, "_r.png")
    for n in ns:
        state(K, n / 20.0)
        bpy.context.scene.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        r = load(tmp)
        ref = load(os.path.join(REF, "f_%03d.png" % (n + 1)))
        a = r[..., 3:4] * 0.65
        over = ref * 0.5 * (1 - a) + r * a
        over[..., 3] = 1
        ref[..., 3] = 1
        # (a frame number bar: n white ticks on the overlay's bottom edge, every 10 a tall one)
        for j in range(n):
            x = 4 + j * 3
            if x < W:
                h = 10 if (j + 1) % 10 == 0 else 5
                over[0:h, x, :3] = 1
        tiles.append(np.concatenate([ref, over], axis=1))
    rows = []
    for i in range(0, len(tiles), cols):
        row = tiles[i:i + cols]
        while len(row) < cols:
            row.append(np.zeros_like(tiles[0]))
        rows.append(np.concatenate(row, axis=1))
    img = np.concatenate(rows[::-1], axis=0)  # (Blender images are bottom-up)
    h, w = img.shape[:2]
    out = bpy.data.images.new("RX_sheet", w, h, alpha=True)
    out.pixels = img.ravel()
    out.filepath_raw = os.path.join(OUT, out_name)
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    return os.path.join(OUT, out_name)


def check(keys_file="keys.json", step=0.025):
    # every part's corners over the whole timeline: crossing the net plane (z = 0) where the net is
    # (the real net: y 6.58 to 11.18), or under the floor
    K = json.load(open(os.path.join(OUT, keys_file)))
    end = K["pose"][-1]["t"]
    bad = []
    t = 0.0
    while t <= end + 1e-6:
        world = pose(root_at(K["pose"], t), joints_at(K["pose"], t))
        for n, m in world.items():
            if n == "HumanoidRootPart":
                continue
            sx, sy, sz = PARTS[n]
            zs, ys = [], []
            for cx in (-0.5, 0.5):
                for cy in (-0.5, 0.5):
                    for cz in (-0.5, 0.5):
                        v = m @ Vector((cx * sx, cy * sy, cz * sz))
                        zs.append(v.z)
                        ys.append(v.y)
            if max(zs) > -0.05 and min(zs) < 0.05 and max(ys) > 6.5 and min(ys) < 11.3:
                bad.append("t=%.3f %s through the net (z %.2f..%.2f)" % (t, n, min(zs), max(zs)))
            elif max(zs) > -0.05 and max(ys) > 6.5 and min(ys) < 11.3 and t < 5.6:
                bad.append("t=%.3f %s on the far side (z max %.2f)" % (t, n, max(zs)))
            if min(ys) < -0.05:
                bad.append("t=%.3f %s under the floor (y %.2f)" % (t, n, min(ys)))
        t += step
    return bad


def single(keys_file, ref_path, out_name, t=0.0, w=427, h=240):
    # one state against one picture (the owner's pose reference): picture | overlay | render alone
    global W, H
    K = json.load(open(os.path.join(OUT, keys_file)))
    W0, H0 = W, H
    W, H = w, h
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = w, h
    keep = set("RX_" + n for n in PARTS) | {"RX_Ball", "RX_Cam"}
    hidden = [o for o in bpy.data.objects if o.name.startswith("RX_") and o.name not in keep]
    for o in hidden:
        o.hide_render = True
    try:
        state(K, t)
        tmp = os.path.join(OUT, "_r.png")
        sc.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        r = load(tmp)
        ref = load(ref_path)
        a = r[..., 3:4] * 0.6
        over = ref * 0.6 * (1 - a) + r * a
        over[..., 3] = 1
        ref[..., 3] = 1
        alone = r.copy()
        alone[..., :3] = alone[..., :3] * alone[..., 3:4] + 0.15 * (1 - alone[..., 3:4])
        alone[..., 3] = 1
        img = np.concatenate([ref, over, alone], axis=1)
        o = bpy.data.images.new("RX_single", img.shape[1], img.shape[0], alpha=True)
        o.pixels = img.ravel()
        o.filepath_raw = os.path.join(OUT, out_name)
        o.file_format = "PNG"
        o.save()
        bpy.data.images.remove(o)
    finally:
        for o in hidden:
            o.hide_render = False
        W, H = W0, H0
        sc.render.resolution_x, sc.render.resolution_y = W0, H0
    return os.path.join(OUT, out_name)

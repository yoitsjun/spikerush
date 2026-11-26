# Writes keys.json for the whole reference (frame numbers n at 20 fps; t = n / 20).
# Angles: Roblox CFrame.Angles degrees in each joint's frame. Shoulder/hip +X = forward/up,
# right shoulder +Z = out to his side (left shoulder -Z), knee -X = bend, waist/neck +X = lean back.
# Facing: root yaw 90 = toward -X (along the net), 0 = toward -z (his own court), 180 = toward +z (the net).
import json

POSES = {
    "toss": {"RightShoulder": [160, 0, 0], "LeftShoulder": [-12, 0, -6], "Neck": [8, 0, 0], "LeftHip": [4, 0, 0], "RightHip": [-4, 0, 0]},
    "tossed": {"RightShoulder": [178, 0, 4], "LeftShoulder": [-20, 0, -6], "Neck": [18, 0, 0], "LeftHip": [4, 0, 0], "RightHip": [-4, 0, 0]},
    "dip": {"RightShoulder": [-50, 0, 10], "LeftShoulder": [-50, 0, -10], "Waist": [-22, 0, 0], "Neck": [10, 0, 0], "LeftHip": [50, 0, 0], "RightHip": [50, 0, 0], "LeftKnee": [-75, 0, 0], "RightKnee": [-75, 0, 0]},
    "lift": {"RightShoulder": [40, 0, 60], "LeftShoulder": [40, 0, -60], "Waist": [6, 0, 0], "Neck": [6, 0, 0], "LeftHip": [6, 0, 0], "RightHip": [-6, 0, 0], "LeftKnee": [-8, 0, 0], "RightKnee": [-8, 0, 0]},
    "wings": {"RightShoulder": [20, 0, 112], "LeftShoulder": [20, 0, -112], "RightElbow": [10, 0, 0], "LeftElbow": [10, 0, 0], "Waist": [8, 0, 0], "Neck": [4, 0, 0], "LeftHip": [26, 0, -4], "RightHip": [-16, 0, 4], "LeftKnee": [-12, 0, 0], "RightKnee": [-20, 0, 0]},
    # (the owner's picture and words: "chest bent, arm back drawn like a spike pose, legs up", "now cock
    # one arm back and its perfect", a cocked-arm reference: "like this kinda": back
    # arched, the right (hitting) arm cocked: upper arm out to his side and drawn back, elbow bent
    # 90 with the forearm up by his head (angles solved for that); the left reaching straight up at the ball; both
    # legs tucked up behind him, eyes on the ball)
    "reach": {"Waist": [22, 18, 0], "Neck": [22, -8, 0], "RightShoulder": [82.4, 13, 120.9], "RightElbow": [90, 0, 0], "LeftShoulder": [168, 0, -10], "LeftElbow": [4, 0, 0], "LeftHip": [42, 0, -10], "LeftKnee": [-90, 0, 0], "RightHip": [18, 0, 10], "RightKnee": [-95, 0, 0]},
    "hang": {"RightShoulder": [176, 0, -12], "RightElbow": [2, 0, 0], "LeftShoulder": [40, 0, -30], "LeftElbow": [20, 0, 0], "Waist": [4, 0, 0], "Neck": [6, 0, 0], "LeftHip": [8, 0, -6], "RightHip": [2, 0, 6], "LeftKnee": [-14, 0, 0], "RightKnee": [-18, 0, 0]},
    "hit": {"RightShoulder": [70, 0, 6], "RightElbow": [6, 0, 0], "LeftShoulder": [-20, 0, -24], "LeftElbow": [20, 0, 0], "Waist": [-26, 0, 0], "Neck": [-6, 0, 0], "LeftHip": [36, 0, -4], "RightHip": [24, 0, 4], "LeftKnee": [-30, 0, 0], "RightKnee": [-36, 0, 0]},
    "land": {"RightShoulder": [30, 0, 14], "RightElbow": [30, 0, 0], "LeftShoulder": [-24, 0, -20], "LeftElbow": [24, 0, 0], "Waist": [-30, 0, 0], "Neck": [18, 0, 0], "LeftHip": [70, 0, -8], "RightHip": [50, 0, 8], "LeftKnee": [-100, 0, 0], "RightKnee": [-80, 0, 0]},
}

# (n, pose, root position, root angles)
# (he faces along the net, -X, for the toss; turns through the net to face +X, the stands, in the air;
# then faces the net, +z, for the reach, the hang and the hit)
BODY = [
    (0, "toss", [0, 3.2, -2.0], [0, 90, 0]),
    (15, "toss", [0, 3.2, -2.0], [0, 90, 0]),
    (17, "tossed", [0, 3.25, -2.0], [0, 90, 0]),
    (18, "dip", [0, 3.12, -2.0], [0, 112, 0]),
    (19, "dip", [0, 3.12, -2.0], [0, 135, 0]),
    (20, "lift", [0, 4.8, -1.9], [0, 160, 0]),
    (21, "lift", [0, 8.5, -1.8], [0, 180, 0]),
    (23, "wings", [0, 9.4, -1.7], [0, -135, 0]),
    (25, "wings", [0, 9.6, -1.6], [0, -90, 0]),
    (47, "wings", [0, 9.8, -1.5], [0, -90, 0]),
    (48, "reach", [0, 9.2, -1.4], [0, -135, 0]),
    (51, "reach", [0, 8.7, -1.3], [0, 180, 0]),
    (68, "reach", [0, 8.2, -1.25], [0, 180, 0]),
    (73, "hang", [0, 7.05, -1.2], [0, 180, 0]),
    (111, "hang", [0, 7.0, -1.2], [0, 180, 0]),
    (112, "hit", [0, 7.0, -1.4], [0, 180, 0]),
    (114, "hit", [0, 5.2, -1.4], [0, 180, 0]),
    (116, "land", [0, 3.3, -1.3], [0, 180, 0]),
    (139, "land", [0, 3.3, -1.3], [0, 180, 0]),
]

# (n, camera position, look at, roll, fov, cut?)
CAM = [
    (0, [-0.46, 5.26, -6.9], [-0.46, 5.56, 0], 0, 70, False),
    (15, [-0.43, 5.6, -5.6], [-0.43, 5.9, 0], 0, 70, False),
    (17, [-0.3, 5.5, -4.9], [-0.6, 6.2, 0], 0, 70, False),
    (19, [-0.6, 5.4, -4.8], [-14, 5.6, -1], 0, 70, False),
    (21, [-3.0, 2.0, -4.0], [3, 14, -1.8], 0, 70, False),
    (23, [4.0, 2.0, -3.0], [8, 0, -2], 0, 70, False),
    (25, [9.0, 0.6, -2.5], [20, 0.4, -2], 0, 70, False),
    (26, [14, 0.35, -2.2], [0, 4.5, -1.6], 0, 70, False),
    (27, [11, 0.6, -2.0], [0, 7, -1.6], 25, 70, False),
    (28, [2.6, 6.0, -1.9], [0, 9.0, -0.8], 10, 70, False),
    (30, [2.6, 7.4, -3.6], [0.3, 8.2, -1.7], 0, 70, False),
    (39, [3.2, 7.0, -3.2], [0.2, 8.4, -1.6], 0, 70, False),
    (44, [4.0, 6.4, -2.0], [0, 9.6, -1.6], 0, 70, False),
    (46, [4.4, 6.8, -1.7], [0, 9.8, -1.6], 0, 70, False),
    (47, [5.0, 9.4, -1.6], [0, 9.7, -1.6], 0, 70, False),
    (48, [2.0, 8.6, -0.3], [1.0, 7.5, 1.5], 0, 70, False),
    (50, [0.8, 4.0, -0.6], [0.6, 0, -0.5], 0, 70, False),
    # (the picture's angle: low at his left side, a little toward the net; the net on the left of
    # the frame and him facing it)
    (51, [1.2, 3.4, -4.0], [0, 9.0, -1.3], 0, 70, False),
    (56, [2.3, 4.0, -8.3], [3.0, 9.8, -1.3], 0, 70, False),
    (66, [2.5, 3.8, -8.7], [3.0, 9.5, -1.3], 0, 70, False),
    (68, [-1.0, 7.4, 1.15], [-0.6, 9.2, -1.3], 0, 70, False),
    (70, [1.0, 8.5, 3.8], [0.1, 9.0, -1.3], 0, 70, False),
    (72, [0.4, 8.3, 6.0], [0.1, 9.1, -1.3], 0, 70, False),
    (73, [0.4, 8.2, 4.4], [0, 8.4, -1.2], -3, 70, True),
    (74, [0.4, 8.2, 4.6], [0, 8.4, -1.2], 0, 70, False),
    (111, [0.4, 8.0, 11.5], [0, 8.3, -1.2], 0, 70, False),
    (112, [0.6, 0.8, 6.5], [0.4, 3.5, -3], 0, 70, True),
    (139, [0.6, 0.8, 6.5], [0.4, 3.5, -3], 0, 70, False),
]

# (n, position, on his hand?) (a hand key's position is only the spline's neighbour)
BALL = [
    (0, [0, 6.8, -2], 1.1),
    (15, [0, 6.8, -2], 1.1),
    (16, [-0.3, 7.6, -2], None),
    (18, [-0.4, 10.5, -1.9], None),
    (21, [-0.4, 16, -1.8], None),
    (50, [1.0, 13.0, -0.5], None),
    (56, [2.5, 13.3, -1.0], None),
    (66, [2.4, 13.0, -1.0], None),
    (70, [-0.8, 11.0, -0.8], None),
    (72, [-1.1, 10.4, -1.2], (0.5, 1.0)),
    (112, [-1.1, 10.4, -1.2], (0.5, 1.0)),
    (113, [-0.6, 5.0, 0.9], None),
    (114, [-0.6, 0.65, 1.6], None),
    (139, [-0.6, 0.65, 1.6], None),
]

# (the owner, 2026-11-26: "he's clipping through the net": everything back from the net, the
# spread-arm part furthest, cameras with him; the wide shot and the ball's landing stay put)
def dz(n):
    if n >= 112:
        return 0.0
    return -1.7 if 23 <= n <= 48 else -1.2
BODY = [(n, p, [pos[0], pos[1], pos[2] + (dz(n) if n < 112 else -1.2)], r) for n, p, pos, r in BODY]
CAM = [(n, [pos[0], pos[1], pos[2] + dz(n)], [lk[0], lk[1], lk[2] + dz(n)], roll, fov, cut) for n, pos, lk, roll, fov, cut in CAM]
BALL = [(n, [pos[0], pos[1], pos[2] + (dz(n) if n < 113 else 0.0)], hand) for n, pos, hand in BALL]

# (the owner, 2026-11-26: "make him spike on either the left or right hand side": the whole thing
# 10 studs toward the -X post (at -16), cameras and ball with him; the wide shot framed for it)
XS = -15.0
BODY = [(n, p, [pos[0] + XS, pos[1], pos[2]], r) for n, p, pos, r in BODY]
CAM = [(n, [pos[0] + XS, pos[1], pos[2]], [lk[0] + XS, lk[1], lk[2]], roll, fov, cut) for n, pos, lk, roll, fov, cut in CAM]
BALL = [(n, [pos[0] + XS, pos[1], pos[2]], hand) for n, pos, hand in BALL]

# (2026-11-26: played on the real Nationals court, whose net is taller than the old cutscene box's:
# tape top 11.18 (2.43 m at 4.6 studs/m) instead of 7.8. Heights above standing stretch so he hangs
# with the tape at his chest as before; the cameras and the ball rise with him by the same amount at
# each moment; the wide shot's camera stays on the floor and looks up higher.)
TAPE_NEW, HANG = 11.18, 7.05
KY = (TAPE_NEW - 0.75 - 3.2) / (HANG - 3.2)
def fy(y):
    return y if y <= 3.2 else 3.2 + (y - 3.2) * KY
def root_y(n):
    if n <= BODY[0][0]:
        return BODY[0][2][1]
    for (a, _, pa, _), (b, _, pb, _) in zip(BODY, BODY[1:]):
        if a <= n <= b:
            u = (n - a) / (b - a) if b > a else 0
            return pa[1] + (pb[1] - pa[1]) * u
    return BODY[-1][2][1]
def lift(n):
    y = root_y(n)
    return fy(y) - y
CAM = [(n, [pos[0], pos[1] + (lift(n) if n < 112 else 0), pos[2]], [lk[0], lk[1] + (lift(n) if n < 112 else 2.5), lk[2]], roll, fov, cut) for n, pos, lk, roll, fov, cut in CAM]
BALL = [(n, [pos[0], pos[1] + (lift(n) if n < 113 else 0), pos[2]], hand) for n, pos, hand in BALL]
BODY = [(n, p, [pos[0], fy(pos[1]), pos[2]], r) for n, p, pos, r in BODY]

K = {"pose": [], "cam": [], "ball": []}
for n, p, pos, r in BODY:
    K["pose"].append({"t": n / 20, "p": pos, "r": r, "j": POSES[p], "name": p})
for n, pos, look, roll, fov, cut in CAM:
    k = {"t": n / 20, "pos": pos, "look": look, "roll": roll, "fov": fov}
    if cut:
        k["cut"] = True
    K["cam"].append(k)
for n, pos, hand in BALL:
    k = {"t": n / 20, "pos": pos}
    if isinstance(hand, tuple):  # (the owner: the ball in front of the top of his hand, not on it)
        k["hand"], k["front"] = hand
    elif hand is not None:
        k["hand"] = hand
    K["ball"].append(k)
json.dump(K, open(__file__.replace("gen.py", "keys.json"), "w"), indent=1)
print("keys", len(K["pose"]), len(K["cam"]), len(K["ball"]))

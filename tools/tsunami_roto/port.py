# Puts the Blender-matched take (keys.json) and scene.lua into StoryCutscene.lua.
import io, json, os
HERE = os.path.dirname(os.path.abspath(__file__))
K = json.load(open(os.path.join(HERE, "keys.json")))


def num(x):
    s = ("%.3f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def vec(a):
    return "{ " + ", ".join(num(x) for x in a) + " }"


lines = ["{", "\tpose = {"]
for k in K["pose"]:
    j = ", ".join("%s = %s" % (n, vec(v)) for n, v in sorted(k["j"].items()))
    lines.append("\t\t{ t = %s, p = %s, r = %s, j = { %s } }, -- %s" % (num(k["t"]), vec(k["p"]), vec(k["r"]), j, k.get("name", "")))
lines.append("\t},")
lines.append("\tcam = {")
for k in K["cam"]:
    extra = ", cut = true" if k.get("cut") else ""
    lines.append("\t\t{ t = %s, pos = %s, look = %s, roll = %s, fov = %s%s }," % (num(k["t"]), vec(k["pos"]), vec(k["look"]), num(k["roll"]), num(k["fov"]), extra))
lines.append("\t},")
lines.append("\tball = {")
for k in K["ball"]:
    extra = (", hand = %s" % num(k["hand"])) if "hand" in k else ""
    if "front" in k:
        extra += ", front = %s" % num(k["front"])
    lines.append("\t\t{ t = %s, pos = %s%s }," % (num(k["t"]), vec(k["pos"]), extra))
lines.append("\t},")
lines.append("}")
take = "\n".join(lines)

scene = io.open(os.path.join(HERE, "scene.lua"), encoding="utf-8").read().replace("\r\n", "\n").replace("--@@TAKE@@", take)
# (YeJun's thunderclap after the Tsunami: it uses the same take helpers)
scene = scene + io.open(os.path.join(HERE, "thunder.lua"), encoding="utf-8").read().replace("\r\n", "\n")
p = os.path.join(HERE, "..", "..", "src", "client", "Controllers", "StoryCutscene.lua")
raw = io.open(p, encoding="utf-8", newline="").read(); eol = "\r\n" if "\r\n" in raw else "\n"; s = raw.replace("\r\n", "\n")
a = s.index("-- Kaien's Tsunami, ")
b = s.index("-- Plays cutscene `name` and returns when it's over")
old = s.find("-- YeJun's thunder spike, the black thunderclap, and the cut to black\nSCENES.thunderclap")
if old >= 0:
    s = s[:old] + s[a:]
    a = s.index("-- Kaien's Tsunami, ")
    b = s.index("-- Plays cutscene `name` and returns when it's over")
s = s[:a] + scene + s[b:]
# (the hand-posed reach is gone: the take carries every pose now)
i = s.find("\t-- the owner's picture (\"make him actually hit this pose\")")
if i >= 0:
    j = s.index("\tHit = pose(", i)
    s = s[:i] + s[j:]
io.open(p, "w", encoding="utf-8", newline="").write(s.replace("\n", eol))
print("ok", len(take.splitlines()), "take lines")

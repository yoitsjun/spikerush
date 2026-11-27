"""Number-less kits for the Style tab's own numbers (the owner, 2026-11-26: "on the jerseys let you
choose the number on it"): each story team's kit with no number, and where its numbers go and in which
colours, so the game can lay a player's own number over it (StoryLook.dressLook). Writes
out/<Team>_Blank.png and _Blank_pants.png, and out/blank_numbers.json."""
import json, os
import gen

out = {}
for team, spec in gen.TEAMS.items():
    if not spec.get("numbers") or spec.get("coach") or spec.get("players"):
        continue
    shirt, pants = gen.build(team, spec, None)
    shirt.save(os.path.join(gen.OUT, "%s_Blank.png" % team))
    pants.save(os.path.join(gen.OUT, "%s_Blank_pants.png" % team))
    s = dict(spec, team=spec.get("as", team))
    _, _, _, info = gen.STYLES[s["style"]](s)
    npx, ny = info.get("numPx", 64), info.get("numY", 76)
    fill, outline = info["num"], info.get("numStroke")
    if outline is None:
        outline = gen.lerp(info["upper"], (0, 0, 0), 0.6) if gen.luma(fill) > gen.luma(info["upper"]) else (245, 245, 245)
    sp = gen.SPONSOR.get(team)
    if sp and sp[2] == "front":
        ny, npx = ny + 8, npx - 8
    out[team] = {"fill": [int(v) for v in fill], "stroke": [int(v) for v in outline],
                 "fx": round((info.get("numX", 128) - 64) / 128, 3), "fy": round(ny / 128, 3), "fs": round(npx / 128, 3),
                 "by": round(66 / 128, 3), "bs": round((npx + 16) / 128, 3)}
    print(team, "ok")
json.dump(out, open(os.path.join(gen.OUT, "blank_numbers.json"), "w"), indent=1)

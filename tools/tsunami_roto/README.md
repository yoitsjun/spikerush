# Kaien's Tsunami cutscene: the rotoscoped take

The take in `StoryCutscene.lua` (`TSUNAMI_TAKE`) was matched in Blender against the owner's reference
video, frame by frame, with Kaien's real rig posed by `AnimationController.poseModel`'s maths.

- `gen.py`: every key (poses, his path and turns, the camera path, the ball), in frame numbers at
  20 fps. Edit here, then run it to write `keys.json`.
- `roto.py`: run inside Blender (MCP `execute_blender_code` with `runpy.run_path`). `build()` makes the
  rig and the arena's net in Roblox space; `sheet([frames], name)` renders frames over the reference
  frames (the video's frames are not in the repo: point `REF` at a folder of 20 fps crops, 854x378);
  `single(keys, picture, name, t)` checks one moment against a picture; `check()` reports any part
  through the net or the floor over the whole take.
- `port.py` + `scene.lua`: write the take and the scene code into `StoryCutscene.lua`
  (paths in `port.py` point at this machine's scratchpad; adjust `HERE`).

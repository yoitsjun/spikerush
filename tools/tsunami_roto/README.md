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
  (see Paths below).

## YeJun's thunderclap

- `thunder_take.lua`: YeJun's take (poses, his path, Isao's set, the camera, the ball), matched to the
  owner's references: the run-up from mid court (their approach photo sequence: jog strides, the long
  step with the arms forward, the penultimate step with both arms swung back, the two-foot plant with
  a squeak per foot), the hang in profile (their anime frame: one arm up at the ball, the right drawn
  back, a leg kicked back), the hit with the right hand. Times are in seconds.
- `thunder.lua`: the scene (the takeoff ring and cracks, the climbing bolt, the black thunderclap with
  the strikes and the flash on his hand, the tilted landing shot) and its sound cues. Its take section
  is a copy of `thunder_take.lua`: edit one, copy it into the other.
- Both scenes' sounds come from `Assets.Sounds`; `BlackHoleSuck` starts 1.07 s before each spike so
  its hard stop lands on the hit.
- Paths: `roto.py` reads its working folder from `ROTO_ROOT` (default: this folder); `port.py` writes
  `src/client/Controllers/StoryCutscene.lua` relative to this folder.
- Studio checks: Workspace attribute `TestCutscene` = "tsunami" / "thunderclap" plays one;
  `CutsceneAt` = t holds that moment; `CutsceneSlow` = a time scale.

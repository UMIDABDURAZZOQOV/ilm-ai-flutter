# Ilmo motion

`gen_motion.py` is the source of Ilmo's animation. It writes two files next to it:

- `ilmo_motion.json`: copy it to `assets/mascot/ilmo_motion.json`. The app plays it
  with its own renderer (`lib/core/widgets/ilmo_rig.dart`); no Rive runtime ships.
- `ilmo/scene.rml`: the same motion as a Rive project, for previewing in the Rive CLI
  (`rive ilmo`). It needs `ilmo/img/` with the part images and `head_plate.png`.

To review a change, render frames from the app renderer:

```
ILMO_FRAMES=<dir> flutter test test/ilmo_frames_tool_test.dart
```

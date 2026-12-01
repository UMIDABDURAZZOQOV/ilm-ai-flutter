"""Ilmo v2: the app's body parts plus a fully vector face and antenna.

Face, brows, mouths and antenna are Rive vector shapes, so blinks, gaze,
expressions and talking are continuous motion rather than swapped pictures.
Coordinates of face parts are in the head image's pixel space, centred.

usage: python gen_v2.py [preview-state]
"""
import math
import sys
from pathlib import Path

PREVIEW = sys.argv[1] if len(sys.argv) > 1 else "idle"
BACKDROP = "--backdrop" in sys.argv  # light app background, only for preview videos
FPS = 60
PI = math.pi
EASES = {
    "io": (0.42, 0, 0.58, 1),
    "out": (0, 0, 0.58, 1),
    "in": (0.42, 0, 1, 1),
    "back": (0.34, 1.56, 0.64, 1),
    "snap": (0.2, 0.9, 0.3, 1),
    "soft": (0.25, 0.1, 0.25, 1),
}
NAVY = "FF2B1F66"
MOUTH = "FF5B1530"
TONGUE = "FFF0707F"

out = []
w = out.append


def key(frame, value, ease="io"):
    return (frame, value, ease)


# ---- ids --------------------------------------------------------------------
IDS = {}
_next = [20]


def nid(name):
    if name not in IDS:
        IDS[name] = f"0:{_next[0]}"
        _next[0] += 1
    return IDS[name]


# Animated controls and their rest values.
REST = {
    ("root", "y"): 682, ("root", "scaleX"): 1, ("root", "scaleY"): 1,
    ("head", "rotation"): 0, ("head", "y"): -236,
    ("armL", "rotation"): 0, ("armR", "rotation"): 0,
    ("bootL", "rotation"): 0, ("bootR", "rotation"): 0,
    ("shadow", "scaleX"): 1,
    ("antenna", "rotation"): 0, ("glow", "scaleX"): 1, ("glow", "scaleY"): 1, ("glow", "opacity"): 0.85,
    ("eyeL", "scaleY"): 1, ("eyeR", "scaleY"): 1, ("eyeL", "scaleX"): 1, ("eyeR", "scaleX"): 1,
    ("lookL", "x"): 0, ("lookL", "y"): 0, ("lookR", "x"): 0, ("lookR", "y"): 0,
    ("browL", "y"): 35, ("browR", "y"): 35, ("browL", "rotation"): 0, ("browR", "rotation"): 0,
    ("mouth", "scaleX"): 1, ("mouth", "scaleY"): 1, ("mouth", "x"): 7, ("mouth", "y"): 114.5,
    ("bendL", "value"): 0, ("bendR", "value"): 0,
}
# Shapes switched on and off (eye modes, highlights, mouths).
SWITCHES = ["irisL", "irisR", "arcL", "arcR", "hiL", "hiR", "starL", "starR",
            "smile", "grin", "oh", "frown", "flat"]
SWITCH_REST = {"irisL": 1, "irisR": 1, "arcL": 0, "arcR": 0, "hiL": 1, "hiR": 1,
               "starL": 0, "starR": 0, "smile": 1, "grin": 0, "oh": 0, "frown": 0, "flat": 0}
for name, _ in REST:
    nid(name)
for name in SWITCHES:
    nid(name)

# Face presets: which switches are on.
FACE = {
    "neutral": {"smile"},
    "happy": {"arc", "grin"},
    "grin": {"grin"},
    "celebrate": {"star", "grin"},
    "sad": {"frown"},
    "think": {"flat"},
    "oh": {"oh"},
    "talk_open": {"grin"},
}


def switches_for(preset):
    on = FACE[preset]
    state = {}
    eyes_arc = "arc" in on
    star = "star" in on
    for side in "LR":
        state[f"iris{side}"] = 0 if eyes_arc else 1
        state[f"arc{side}"] = 1 if eyes_arc else 0
        state[f"hi{side}"] = 0 if (eyes_arc or star) else 1
        state[f"star{side}"] = 1 if star else 0
    for m in ("smile", "grin", "oh", "frown", "flat"):
        state[m] = 1 if m in on else 0
    return state


def face_tracks(segments, duration):
    tracks = {s: [] for s in SWITCHES}
    for frame, preset in segments:
        st = switches_for(preset)
        for s in SWITCHES:
            tracks[s].append(key(frame, st[s], "hold"))
    st = switches_for(segments[-1][1])
    for s in SWITCHES:
        tracks[s].append(key(duration, st[s], "hold"))
    return {(s, "opacity"): v for s, v in tracks.items()}


def track_xml(prop, keys):
    lines = [f'                <KeyedProperty property="{prop}">']
    for frame, value, ease in sorted(keys, key=lambda k: k[0]):
        attrs = f'value="{value:.4f}" frame="{frame}"'
        if ease in ("hold", "linear"):
            lines.append(f'                    <KeyFrameDouble {attrs} interpolationType="{ease}"/>')
        else:
            x1, y1, x2, y2 = EASES[ease]
            lines.append(f'                    <KeyFrameDouble {attrs} interpolationType="cubic">')
            lines.append(f'                        <CubicEaseInterpolator x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"/>')
            lines.append('                    </KeyFrameDouble>')
    lines.append("                </KeyedProperty>")
    return lines


APP_ONLY = {"bendL", "bendR"}
EXPORT = {}


def animation(aid, name, duration, loop, tracks, faces):
    full = {k: [key(0, v), key(duration, v)] for k, v in REST.items()}
    full.update(tracks)
    full.update(face_tracks(faces, duration))
    if not loop and name != "idle":
        # A reaction that ends away from the rest pose recovers to it, so the
        # idle loop that follows starts without a jump.
        rest = dict(REST) | {(s_, "opacity"): v for s_, v in SWITCH_REST.items()}
        if any(abs(sorted(k)[-1][1] - rest[t]) > 1e-3 for t, k in full.items()):
            end = duration + 30
            for t, k in full.items():
                k = sorted(k, key=lambda x: x[0])
                last = k[-1]
                hold = t[1] == "opacity" and t[0] in SWITCHES
                k[-1] = (last[0], last[1], "hold" if hold else "io")
                full[t] = k + [key(end - (26 if hold else 0), rest[t], "hold" if hold else "io"), key(end, rest[t], "hold" if hold else "io")]
            duration = end
    EXPORT[name] = {"duration": duration, "loop": loop,
                    "tracks": {f"{o}.{p}": [[f, round(v, 4), e] for f, v, e in sorted(k, key=lambda x: x[0])]
                               for (o, p), k in full.items()}}
    full = {k: v for k, v in full.items() if k[0] not in APP_ONLY}
    lines = [f'        <LinearAnimation{" loopValue=\"loop\"" if loop else ""} duration="{duration}" fps="{FPS}" name="{name}" id="{aid}">']
    by_object = {}
    for (obj, prop), keys in full.items():
        by_object.setdefault(obj, []).append((prop, keys))
    for obj, props in by_object.items():
        lines.append(f'            <KeyedObject objectId="{IDS[obj]}">')
        for prop, keys in props:
            lines += track_xml(prop, keys)
        lines.append("            </KeyedObject>")
    lines.append("        </LinearAnimation>")
    return lines


def alt(start, end, step, a, b, ease="io"):
    keys, f, i = [], start, 0
    while f <= end:
        keys.append(key(f, a if i % 2 == 0 else b, ease))
        f += step
        i += 1
    return keys


def blink(frame, prop_keys=None, closed=0.08, length=8):
    """Eye scaleY keys for one blink starting at frame."""
    return [key(frame, 1, "in"), key(frame + length // 2, closed, "out"), key(frame + length, 1)]


def both(track, keys):
    return {(f"{track}L", p): k for p, k in keys.items()} | {(f"{track}R", p): k for p, k in keys.items()}


def look(keys):
    return {("lookL", "x"): [key(f, x, e) for f, x, _, e in keys], ("lookR", "x"): [key(f, x, e) for f, x, _, e in keys],
            ("lookL", "y"): [key(f, y, e) for f, _, y, e in keys], ("lookR", "y"): [key(f, y, e) for f, _, y, e in keys]}


# ---- animations -------------------------------------------------------------
ANIMS = []


def add(aid, name, duration, loop, tracks, faces):
    ANIMS.append((aid, name, duration, loop, tracks, faces))


eye_blinks = [key(0, 1)] + blink(70)[0:] + blink(168) + blink(181) + [key(240, 1)]
add("0:600", "idle", 240, True, {
    ("root", "scaleY"): [key(0, 1), key(120, 1.016), key(240, 1)],
    ("root", "scaleX"): [key(0, 1), key(120, 0.993), key(240, 1)],
    ("head", "y"): [key(0, -236), key(130, -233), key(240, -236)],
    ("head", "rotation"): [key(0, -0.025), key(120, 0.025), key(240, -0.025)],
    ("antenna", "rotation"): [key(0, 0.05), key(40, 0.06), key(150, -0.05), key(240, 0.05)],
    ("glow", "opacity"): [key(0, 0.55), key(60, 0.95), key(120, 0.55), key(180, 0.95), key(240, 0.55)],
    ("glow", "scaleX"): [key(0, 0.9), key(60, 1.08), key(120, 0.9), key(180, 1.08), key(240, 0.9)],
    ("glow", "scaleY"): [key(0, 0.9), key(60, 1.08), key(120, 0.9), key(180, 1.08), key(240, 0.9)],
    ("armL", "rotation"): [key(0, 0.05), key(130, -0.03), key(240, 0.05)],
    ("armR", "rotation"): [key(0, -0.05), key(130, 0.03), key(240, -0.05)],
    ("bendL", "value"): [key(0, 0.04), key(130, 0.14), key(240, 0.04)],
    ("bendR", "value"): [key(0, 0.0), key(130, -0.1), key(240, 0.0)],
    ("eyeL", "scaleY"): eye_blinks, ("eyeR", "scaleY"): eye_blinks,
    ("browL", "y"): [key(0, 35), key(66, 35), key(72, 33), key(80, 35), key(240, 35)],
    ("browR", "y"): [key(0, 35), key(66, 35), key(72, 33), key(80, 35), key(240, 35)],
    **look([(0, 0, 0, "snap"), (40, 0, 0, "snap"), (46, 5, -2, "hold"), (100, 5, -2, "snap"),
            (106, -4, 1, "hold"), (150, -4, 1, "snap"), (156, 0, 0, "hold"), (240, 0, 0, "hold")]),
}, [(0, "neutral")])

add("0:601", "happy", 84, False, {
    ("root", "y"): [key(0, 682, "out"), key(9, 686, "out"), key(30, 598, "in"), key(46, 682, "out"), key(84, 682)],
    ("root", "scaleY"): [key(0, 1, "out"), key(9, 0.86, "snap"), key(15, 1.08), key(30, 1.0, "in"), key(44, 1.05, "out"), key(48, 0.88, "back"), key(62, 1.0), key(84, 1)],
    ("root", "scaleX"): [key(0, 1, "out"), key(9, 1.12, "snap"), key(15, 0.94), key(30, 1.0, "in"), key(44, 0.97, "out"), key(48, 1.1, "back"), key(62, 1.0), key(84, 1)],
    ("shadow", "scaleX"): [key(0, 1), key(9, 1.06, "out"), key(30, 0.6, "in"), key(47, 1.1, "out"), key(62, 1), key(84, 1)],
    ("head", "y"): [key(0, -236), key(9, -226, "snap"), key(18, -246), key(32, -238), key(48, -224, "back"), key(62, -236), key(84, -236)],
    ("head", "rotation"): [key(0, 0), key(12, -0.07), key(30, 0.06), key(48, -0.04), key(62, 0.02), key(84, 0)],
    ("antenna", "rotation"): [key(0, 0), key(9, -0.1, "snap"), key(16, 0.32), key(28, -0.2), key(40, 0.1), key(48, 0.3, "out"), key(58, -0.18), key(68, 0.08), key(78, -0.03), key(84, 0)],
    ("glow", "opacity"): [key(0, 0.8), key(16, 1), key(40, 1), key(84, 0.8)],
    ("glow", "scaleX"): [key(0, 1), key(16, 1.35, "back"), key(40, 1.2), key(84, 1)],
    ("glow", "scaleY"): [key(0, 1), key(16, 1.35, "back"), key(40, 1.2), key(84, 1)],
    ("armL", "rotation"): [key(0, 0), key(10, 0.4, "snap"), key(18, 1.85, "back"), key(32, 2.0), key(48, 1.6), key(70, 0.15), key(84, 0)],
    ("armR", "rotation"): [key(0, 0), key(10, -0.25, "snap"), key(18, -1.0, "back"), key(32, -1.15), key(48, -0.8), key(70, -0.05), key(84, 0)],
    ("bendL", "value"): [key(0, 0), key(10, -0.3, "snap"), key(20, 0.55, "back"), key(34, 0.35), key(48, 0.7), key(70, 0.1), key(84, 0)],
    ("bendR", "value"): [key(0, 0), key(10, 0.2, "snap"), key(20, -0.45, "back"), key(34, -0.25), key(48, -0.55), key(70, -0.05), key(84, 0)],
    ("bootL", "rotation"): [key(0, 0), key(15, 0.05), key(30, 0.3), key(46, 0), key(84, 0)],
    ("bootR", "rotation"): [key(0, 0), key(15, -0.05), key(30, -0.3), key(46, 0), key(84, 0)],
    ("browL", "y"): [key(0, 35), key(6, 28, "back"), key(70, 28), key(84, 35)],
    ("browR", "y"): [key(0, 35), key(6, 28, "back"), key(70, 28), key(84, 35)],
    ("mouth", "scaleX"): [key(0, 1), key(6, 1.15, "back"), key(30, 1.05), key(48, 1.18), key(70, 1.1), key(84, 1)],
    ("mouth", "scaleY"): [key(0, 1), key(6, 1.2, "back"), key(30, 1.1), key(48, 0.9), key(58, 1.15), key(84, 1)],
    ("eyeL", "scaleY"): [key(0, 1), key(4, 0.9), key(10, 1.15, "back"), key(48, 0.92), key(60, 1.05), key(84, 1)],
    ("eyeR", "scaleY"): [key(0, 1), key(4, 0.9), key(10, 1.15, "back"), key(48, 0.92), key(60, 1.05), key(84, 1)],
}, [(0, "neutral"), (4, "happy"), (74, "grin"), (80, "neutral")])

add("0:602", "celebrate", 126, False, {
    ("root", "y"): [key(0, 682, "out"), key(8, 686, "out"), key(26, 600, "in"), key(42, 682, "out"), key(48, 684, "out"), key(64, 618, "in"), key(80, 682, "out"), key(126, 682)],
    ("root", "scaleY"): [key(0, 1, "out"), key(8, 0.85, "snap"), key(14, 1.09), key(26, 1.0, "in"), key(40, 1.05, "out"), key(44, 0.88, "snap"), key(50, 1.06), key(64, 1.0, "in"), key(78, 1.04, "out"), key(82, 0.9, "back"), key(96, 1), key(126, 1)],
    ("root", "scaleX"): [key(0, 1, "out"), key(8, 1.13, "snap"), key(14, 0.93), key(26, 1.0, "in"), key(40, 0.97, "out"), key(44, 1.1, "snap"), key(50, 0.95), key(64, 1.0, "in"), key(78, 0.97, "out"), key(82, 1.08, "back"), key(96, 1), key(126, 1)],
    ("shadow", "scaleX"): [key(0, 1), key(8, 1.06), key(26, 0.55, "in"), key(43, 1.1), key(64, 0.7, "in"), key(81, 1.08), key(100, 1), key(126, 1)],
    ("head", "y"): [key(0, -236), key(8, -226), key(16, -248), key(30, -236), key(44, -226), key(52, -246), key(66, -236), key(82, -226, "back"), key(98, -236), key(126, -236)],
    ("head", "rotation"): [key(0, 0), key(14, -0.08), key(30, 0.08), key(50, -0.08), key(66, 0.07), key(84, -0.03), key(100, 0), key(126, 0)],
    ("antenna", "rotation"): [key(0, 0), key(8, -0.12, "snap"), key(16, 0.35), key(30, -0.25), key(44, 0.3), key(54, -0.3), key(66, 0.25), key(82, 0.3), key(92, -0.2), key(102, 0.1), key(112, -0.04), key(126, 0)],
    ("glow", "opacity"): [key(0, 0.8), key(14, 1), key(100, 1), key(126, 0.8)],
    ("glow", "scaleX"): [key(0, 1), key(14, 1.25, "back"), key(40, 1.15), key(60, 1.3), key(90, 1.15), key(126, 1)],
    ("glow", "scaleY"): [key(0, 1), key(14, 1.25, "back"), key(40, 1.15), key(60, 1.3), key(90, 1.15), key(126, 1)],
    ("armL", "rotation"): [key(0, 0), key(10, 0.5, "snap"), key(18, 2.0, "back"), key(30, 1.75), key(42, 2.05), key(56, 1.75), key(70, 2.0), key(100, 0.25), key(126, 0)],
    ("armR", "rotation"): [key(0, 0), key(10, -0.3, "snap"), key(18, -1.3, "back"), key(30, -1.0), key(42, -1.35), key(56, -1.0), key(70, -1.3), key(100, -0.1), key(126, 0)],
    ("bendL", "value"): [key(0, 0), key(10, -0.3, "snap"), key(18, 0.6, "back")] + alt(30, 90, 12, 0.2, 0.75) + [key(110, 0.1), key(126, 0)],
    ("bendR", "value"): [key(0, 0), key(10, 0.2, "snap"), key(18, -0.5, "back")] + alt(30, 90, 12, -0.15, -0.6) + [key(110, -0.05), key(126, 0)],
    ("bootL", "rotation"): [key(0, 0), key(26, 0.32), key(42, 0), key(64, 0.28), key(80, 0), key(126, 0)],
    ("bootR", "rotation"): [key(0, 0), key(26, -0.32), key(42, 0), key(64, -0.28), key(80, 0), key(126, 0)],
    ("browL", "y"): [key(0, 35), key(6, 27, "back"), key(110, 27), key(126, 35)],
    ("browR", "y"): [key(0, 35), key(6, 27, "back"), key(110, 27), key(126, 35)],
    ("mouth", "scaleX"): [key(0, 1), key(6, 1.25, "back"), key(110, 1.2), key(126, 1)],
    ("mouth", "scaleY"): [key(0, 1), key(6, 1.3, "back"), key(44, 1.05), key(52, 1.3), key(82, 1.05), key(90, 1.25), key(126, 1)],
    ("eyeL", "scaleX"): [key(0, 1), key(6, 1.12, "back"), key(110, 1.08), key(126, 1)],
    ("eyeR", "scaleX"): [key(0, 1), key(6, 1.12, "back"), key(110, 1.08), key(126, 1)],
    ("eyeL", "scaleY"): [key(0, 1), key(6, 1.12, "back"), key(110, 1.08), key(126, 1)],
    ("eyeR", "scaleY"): [key(0, 1), key(6, 1.12, "back"), key(110, 1.08), key(126, 1)],
}, [(0, "neutral"), (4, "celebrate"), (112, "grin"), (120, "neutral")])

# Encourage (app "encouraging": a wrong answer or a partial score): a short
# "oh no" sigh, then Ilmo looks up, smiles and lifts a fist: keep going.
sad_eye = [key(0, 1), key(10, 0.08, "out"), key(18, 0.88), key(44, 0.9), key(52, 1.08, "back"), key(110, 1.02)]
add("0:603", "sad", 110, False, {
    ("root", "scaleY"): [key(0, 1), key(12, 1.02), key(34, 0.96), key(50, 1.03, "back"), key(66, 0.99), key(80, 1.02), key(110, 1)],
    ("root", "scaleX"): [key(0, 1), key(12, 0.99), key(34, 1.02), key(50, 0.98, "back"), key(66, 1.0), key(110, 1)],
    ("head", "y"): [key(0, -236), key(12, -239), key(34, -226), key(50, -240, "back"), key(66, -234), key(78, -238), key(90, -235), key(110, -236)],
    ("head", "rotation"): [key(0, 0), key(14, -0.03), key(34, 0.13), key(52, -0.04, "back"), key(66, 0.05), key(80, -0.02), key(110, 0)],
    ("antenna", "rotation"): [key(0, 0), key(16, -0.06), key(36, 0.35), key(52, -0.25), key(64, 0.12), key(76, -0.06), key(90, 0.03), key(110, 0)],
    ("glow", "opacity"): [key(0, 0.85), key(34, 0.45), key(50, 1.0), key(110, 0.9)],
    ("glow", "scaleX"): [key(0, 1), key(34, 0.82), key(52, 1.2, "back"), key(110, 1)],
    ("glow", "scaleY"): [key(0, 1), key(34, 0.82), key(52, 1.2, "back"), key(110, 1)],
    ("armL", "rotation"): [key(0, 0), key(34, -0.14), key(56, 0.0), key(110, 0)],
    ("armR", "rotation"): [key(0, 0), key(34, 0.16), key(48, -0.05), key(56, -0.7, "back"), key(96, -0.65), key(110, -0.3)],
    ("bendR", "value"): [key(0, 0), key(34, 0.2), key(56, -0.55, "back"), key(66, -0.4), key(74, -0.6), key(96, -0.5), key(110, -0.2)],
    ("browL", "rotation"): [key(0, 0), key(14, -0.32, "back"), key(110, -0.18)],
    ("browR", "rotation"): [key(0, 0), key(14, 0.32, "back"), key(110, 0.18)],
    ("browL", "y"): [key(0, 35), key(14, 31), key(52, 29), key(110, 31)],
    ("browR", "y"): [key(0, 35), key(14, 31), key(52, 29), key(110, 31)],
    ("eyeL", "scaleY"): sad_eye, ("eyeR", "scaleY"): sad_eye,
    ("mouth", "scaleX"): [key(0, 1), key(14, 0.8), key(44, 0.8), key(54, 1.08, "back"), key(110, 1.05)],
    ("mouth", "y"): [key(0, 114.5), key(14, 118), key(44, 118), key(54, 114.5), key(110, 114.5)],
    **look([(0, 0, 0, "io"), (18, 0, 0, "io"), (34, -2, 6, "io"), (48, -2, 6, "snap"), (54, 2, -3, "io"), (110, 1, -1, "io")]),
}, [(0, "neutral"), (10, "sad"), (50, "neutral")])

add("0:604", "thinking", 180, True, {
    ("root", "scaleY"): [key(0, 1), key(90, 1.012), key(180, 1)],
    ("head", "rotation"): [key(0, -0.13), key(90, -0.17), key(180, -0.13)],
    ("head", "y"): [key(0, -236), key(90, -233), key(180, -236)],
    ("antenna", "rotation"): [key(0, -0.12), key(45, -0.02), key(90, -0.14), key(135, -0.03), key(180, -0.12)],
    ("glow", "opacity"): alt(0, 180, 22, 0.55, 1.0),
    ("glow", "scaleX"): alt(0, 180, 22, 0.9, 1.15),
    ("glow", "scaleY"): alt(0, 180, 22, 0.9, 1.15),
    ("armR", "rotation"): alt(0, 180, 30, 0.3, 0.36),
    ("bendR", "value"): alt(0, 180, 15, 0.75, 0.9),
    ("armL", "rotation"): [key(0, 0.04), key(90, 0.0), key(180, 0.04)],
    ("browL", "y"): [key(0, 28), key(90, 26), key(180, 28)],
    ("browL", "rotation"): [key(0, 0.12), key(180, 0.12)],
    ("browR", "y"): [key(0, 36), key(180, 36)],
    ("browR", "rotation"): [key(0, -0.06), key(180, -0.06)],
    ("mouth", "x"): [key(0, 13), key(180, 13)],
    ("mouth", "scaleX"): [key(0, 0.9), key(90, 0.75), key(180, 0.9)],
    ("eyeL", "scaleY"): [key(0, 1), key(120, 1), key(124, 0.08, "out"), key(128, 1), key(180, 1)],
    ("eyeR", "scaleY"): [key(0, 1), key(120, 1), key(124, 0.08, "out"), key(128, 1), key(180, 1)],
    **look([(0, -6, -8, "io"), (60, -7, -9, "snap"), (66, 4, -9, "io"), (110, 5, -8, "snap"), (116, -6, -8, "io"), (180, -6, -8, "io")]),
}, [(0, "think")])

add("0:605", "wave", 104, False, {
    ("armR", "rotation"): [key(0, 0, "out"), key(10, 0.1, "snap"), key(22, -0.55, "back"), key(80, -0.5, "io"), key(94, -0.1, "out"), key(104, 0)],
    ("bendR", "value"): [key(0, 0), key(16, 0.15), key(26, -0.35, "back")] + alt(34, 78, 11, 0.45, -0.4) + [key(90, 0.1, "out"), key(104, 0)],
    ("head", "rotation"): [key(0, 0), key(18, -0.1), key(46, -0.06), key(72, -0.1), key(104, 0)],
    ("head", "y"): [key(0, -236), key(12, -240), key(30, -236), key(104, -236)],
    ("antenna", "rotation"): [key(0, 0), key(12, 0.18), key(24, -0.12), key(36, 0.06)] + alt(46, 76, 10, -0.05, 0.05) + [key(90, 0.04), key(104, 0)],
    ("root", "scaleY"): [key(0, 1), key(10, 0.97, "snap"), key(22, 1.02), key(36, 1), key(104, 1)],
    ("root", "scaleX"): [key(0, 1), key(10, 1.02, "snap"), key(22, 0.99), key(36, 1), key(104, 1)],
    ("armL", "rotation"): [key(0, 0), key(30, 0.08), key(104, 0)],
    ("browL", "y"): [key(0, 35), key(8, 29, "back"), key(90, 29), key(104, 35)],
    ("browR", "y"): [key(0, 35), key(8, 29, "back"), key(90, 29), key(104, 35)],
    ("mouth", "scaleX"): [key(0, 1), key(8, 1.1, "back"), key(90, 1.05), key(104, 1)],
    ("eyeL", "scaleY"): [key(0, 1), key(60, 1), key(64, 0.08, "out"), key(68, 1), key(104, 1)],
    ("eyeR", "scaleY"): [key(0, 1), key(60, 1), key(64, 0.08, "out"), key(68, 1), key(104, 1)],
    **look([(0, 0, 0, "snap"), (8, 4, -1, "io"), (104, 0, 0, "io")]),
}, [(0, "neutral"), (8, "grin"), (92, "neutral")])

# Talking: the open mouth breathes in size; "oh" shapes punctuate it.
add("0:606", "talking", 120, True, {
    ("head", "rotation"): [key(0, 0.0), key(30, 0.04), key(60, -0.02), key(90, 0.03), key(120, 0.0)],
    ("head", "y"): alt(0, 120, 15, -236, -233),
    ("antenna", "rotation"): alt(0, 120, 15, -0.04, 0.05),
    ("armR", "rotation"): [key(0, -0.1), key(60, -0.35), key(120, -0.1)],
    ("bendR", "value"): [key(0, 0), key(20, -0.35), key(40, 0.15), key(60, -0.4), key(80, 0.1), key(100, -0.3), key(120, 0)],
    ("bendL", "value"): [key(0, 0.05), key(60, 0.2), key(120, 0.05)],
    ("root", "scaleY"): [key(0, 1), key(60, 1.01), key(120, 1)],
    ("mouth", "scaleY"): [key(0, 0.55, "snap"), key(6, 1.0, "snap"), key(12, 0.45, "snap"), key(18, 0.9, "snap"), key(24, 0.5, "snap"),
                          key(30, 1.0, "snap"), key(42, 1.0, "snap"), key(48, 0.4, "snap"), key(54, 0.85, "snap"), key(60, 0.5, "snap"),
                          key(66, 1.05, "snap"), key(72, 0.5, "snap"), key(78, 1.0, "snap"), key(90, 1.0, "snap"), key(96, 0.45, "snap"),
                          key(102, 0.9, "snap"), key(108, 0.5, "snap"), key(114, 0.8, "snap"), key(120, 0.55)],
    ("browL", "y"): [key(0, 35), key(28, 31), key(40, 35), key(76, 31), key(88, 35), key(120, 35)],
    ("browR", "y"): [key(0, 35), key(28, 31), key(40, 35), key(76, 31), key(88, 35), key(120, 35)],
    ("eyeL", "scaleY"): [key(0, 1), key(84, 1), key(88, 0.08, "out"), key(92, 1), key(120, 1)],
    ("eyeR", "scaleY"): [key(0, 1), key(84, 1), key(88, 0.08, "out"), key(92, 1), key(120, 1)],
    **look([(0, 0, 0, "io"), (50, 0, 0, "snap"), (56, 3, 1, "io"), (100, 3, 1, "snap"), (106, 0, 0, "io"), (120, 0, 0, "io")]),
}, [(0, "talk_open"), (34, "oh"), (40, "talk_open"), (82, "oh"), (88, "talk_open")])

add("0:607", "listening", 90, False, {
    ("head", "rotation"): [key(0, 0), key(16, -0.16, "back"), key(60, -0.13), key(90, -0.12)],
    ("head", "y"): [key(0, -236), key(10, -240), key(30, -236), key(90, -236)],
    ("antenna", "rotation"): [key(0, 0), key(10, 0.15), key(22, -0.22), key(36, -0.08), key(50, -0.15), key(90, -0.12)],
    ("glow", "opacity"): [key(0, 0.8), key(14, 1), key(90, 0.9)],
    ("glow", "scaleX"): [key(0, 1), key(14, 1.25, "back"), key(90, 1.05)],
    ("glow", "scaleY"): [key(0, 1), key(14, 1.25, "back"), key(90, 1.05)],
    ("browL", "y"): [key(0, 35), key(10, 29, "back"), key(90, 30)],
    ("browR", "y"): [key(0, 35), key(10, 30, "back"), key(90, 31)],
    ("eyeL", "scaleY"): [key(0, 1), key(6, 1.1, "back"), key(60, 1.04), key(64, 0.08, "out"), key(68, 1.04), key(90, 1.03)],
    ("eyeR", "scaleY"): [key(0, 1), key(6, 1.1, "back"), key(60, 1.04), key(64, 0.08, "out"), key(68, 1.04), key(90, 1.03)],
    ("armR", "rotation"): [key(0, 0), key(20, 0.12), key(90, 0.1)],
    ("bendR", "value"): [key(0, 0), key(20, 0.3), key(90, 0.25)],
    **look([(0, 0, 0, "snap"), (8, 4, -3, "io"), (90, 4, -3, "io")]),
}, [(0, "neutral"), (8, "oh"), (20, "neutral")])

STATES = {name: f"0:{700 + i}" for i, (_, name, *_r) in enumerate(ANIMS)}
ANIM_IDS = {name: aid for aid, name, *_r in ANIMS}
INPUTS = {"happy": "0:800", "celebrate": "0:801", "sad": "0:802", "wave": "0:803",
          "thinking": "0:804", "talking": "0:805"}


# ---- drawing helpers --------------------------------------------------------
def shape(name, x, y, path, paints, ident=None, opacity=None, extra=""):
    i = f' id="{ident}"' if ident else ""
    o = f' opacity="{opacity}"' if opacity is not None else ""
    return [f'<Shape x="{x}" y="{y}"{o}{extra} name="{name}"{i}>', *path, *paints, '</Shape>']


def fill(color):
    return [f'<Fill name="Fill"><SolidColor colorValue="{color}" name="C"/></Fill>']


def stroke(color, thickness):
    return [f'<Stroke thickness="{thickness}" cap="round" join="round" name="Stroke"><SolidColor colorValue="{color}" name="C"/></Stroke>']


def radial(cx, cy, r, stops):
    s = "".join(f'<GradientStop colorValue="{c}" position="{p}"/>' for c, p in stops)
    return [f'<Fill name="Fill"><RadialGradient startX="{cx}" startY="{cy}" endX="{cx + r}" endY="{cy}" name="G">{s}</RadialGradient></Fill>']


def linear(x0, y0, x1, y1, stops):
    s = "".join(f'<GradientStop colorValue="{c}" position="{p}"/>' for c, p in stops)
    return [f'<Fill name="Fill"><LinearGradient startX="{x0}" startY="{y0}" endX="{x1}" endY="{y1}" name="G">{s}</LinearGradient></Fill>']


def ellipse(wd, ht):
    return [f'<Ellipse width="{wd}" height="{ht}" name="Path"/>']


def arc_path(x0, y0, xm, ym, x1, y1, dist, closed=False):
    """Open curve through a middle point with horizontal handles."""
    return ['<PointsPath name="Path">',
            f'<StraightVertex x="{x0}" y="{y0}"/>',
            f'<CubicMirroredVertex x="{xm}" y="{ym}" rotation="0" distance="{dist}"/>',
            f'<StraightVertex x="{x1}" y="{y1}"/>',
            '</PointsPath>']


def indent(lines, n):
    return [" " * n + line for line in lines]


def eye(side, x, y):
    s = side
    body = []
    body.append(f'<Node x="{x}" y="{y}" name="Eye {s}" id="{IDS["eye" + s]}">')
    body.append(f'    <Node name="Look {s}" id="{IDS["look" + s]}">')
    # highlights first (on top), then the iris
    body += indent(shape(f"Star {s}", -8, -11, ['<Star width="20" height="20" points="4" innerRadius="0.32" cornerRadius="1" name="Path"/>'], fill("FFFFFFFF"), IDS["star" + s], 0), 8)
    body.append(f'        <Node name="Highlights {s}" id="{IDS["hi" + s]}">')
    body += indent(shape(f"Shine {s}", -9, -13, ellipse(14, 16), fill("FFFFFFFF")), 12)
    body += indent(shape(f"Spark {s}", 9, 12, ellipse(6.5, 6.5), fill("EEFFFFFF")), 12)
    body.append('        </Node>')
    body += indent(shape(f"Iris {s}", 0, 0, ellipse(46, 57),
                         radial(0, 5, 31, [("FF1A1148", 0), ("FF261C6A", 0.5), ("FF3A2E92", 0.82), ("FF5B4DC2", 1)]), IDS["iris" + s]), 8)
    body.append('    </Node>')
    body += indent(shape(f"Happy arc {s}", 0, 4, arc_path(-17, 7, 0, -9, 17, 7, 10), stroke(NAVY, 7), IDS["arc" + s], 0), 4)
    body.append('</Node>')
    return body


def face():
    f = ['<Node x="0" y="-146" scaleX="1.07" scaleY="1.07" name="Face">']
    # brows
    for s, x in (("L", -50.5), ("R", 64.5)):
        f.append(f'    <Node x="{x}" y="35" name="Brow {s}" id="{IDS["brow" + s]}">')
        f += indent(shape(f"Brow {s} line", 0, 0, arc_path(-13, 4, 0, -3, 13, 4, 7), stroke(NAVY, 6.5)), 8)
        f.append('    </Node>')
    # eyes
    f += indent(eye("L", -48, 83.5), 4)
    f += indent(eye("R", 61.5, 84), 4)
    # mouths, all centred on the mouth node
    f.append(f'    <Node x="7" y="114.5" name="Mouth" id="{IDS["mouth"]}">')
    f += indent(shape("Smile", 0, 0, arc_path(-17, -4, 0, 6, 17, -4, 9), stroke(NAVY, 5.5), IDS["smile"]), 8)
    grin_path = ['<PointsPath isClosed="true" name="Path">',
                 '<StraightVertex x="-21" y="-6" radius="5"/>',
                 '<StraightVertex x="21" y="-6" radius="5"/>',
                 f'<CubicMirroredVertex x="0" y="16" rotation="{PI}" distance="13"/>',
                 '</PointsPath>']
    f.append(f'        <Node name="Grin" opacity="0" id="{IDS["grin"]}">')
    f += indent(shape("Tongue", 0, 9.5, ellipse(19, 10), fill(TONGUE)), 12)
    f += indent(shape("Mouth open", 0, 0, grin_path, fill(MOUTH)), 12)
    f.append('        </Node>')
    f += indent(shape("Oh", 0, 2, ellipse(14, 17), fill(MOUTH), IDS["oh"], 0), 8)
    f += indent(shape("Frown", 0, 2, arc_path(-15, 5, 0, -4, 15, 5, 8), stroke(NAVY, 5.5), IDS["frown"], 0), 8)
    f += indent(shape("Flat", 0, 0, arc_path(-10, 1, 0, -1, 10, 2, 5), stroke(NAVY, 5.5), IDS["flat"], 0), 8)
    f.append('    </Node>')
    f.append('</Node>')
    return f


def antenna():
    a = ['<Node x="0" y="-146" scaleX="1.07" scaleY="1.07" name="Antenna space">',
         f'    <Node x="1" y="-71" name="Antenna" id="{IDS["antenna"]}">']
    a += indent(shape("Ball shine", -9, -61, ellipse(15, 9), fill("D9FFFFFF")), 8)
    a += indent(shape("Ball", 0, -50, ellipse(52, 52),
                      radial(-8, -9, 36, [("FFE9FFFD", 0), ("FF63F0E3", 0.38), ("FF1FC1B8", 0.8), ("FF13958F", 1)])), 8)
    a += indent(shape("Stem", 0, -14, ['<Rectangle width="13" height="34" cornerRadiusTL="6" name="Path"/>'],
                      linear(-6.5, 0, 6.5, 0, [("FF33D6CB", 0), ("FF1BA9A2", 0.6), ("FF0F7E7B", 1)])), 8)
    a += indent(shape("Glow", 0, -50, ellipse(104, 104),
                      radial(0, 0, 52, [("D55CF0E6", 0), ("8A5CF0E6", 0.42), ("305CF0E6", 0.7), ("005CF0E6", 1)]), IDS["glow"], 0.85), 8)
    a += ['    </Node>', '</Node>']
    return a


# ---- document ---------------------------------------------------------------
w('<Rive version="1" kind="fragment">')
w('    <Artboard defaultStateMachineId="0:7" styleId="0:5" width="480" height="720" name="Ilmo" id="0:2">')
w('        <LayoutComponentStyle name="Artboard Style" id="0:5"/>')
if BACKDROP:
    w('        <Fill name="Backdrop"><SolidColor colorValue="FFF7F5FF" name="C"/></Fill>')
w('        <StateMachine name="Ilmo" id="0:7">')
for name in ("happy", "celebrate", "sad", "wave"):
    w(f'            <StateMachineTrigger name="{name}" id="{INPUTS[name]}"/>')
for name in ("thinking", "talking"):
    on = ' value="true"' if PREVIEW == name else ""
    w(f'            <StateMachineBool name="{name}"{on} id="{INPUTS[name]}"/>')
w('            <StateMachineLayer name="Body" id="0:8">')
w('                <AnyState x="0" y="-160">')
for name in ("happy", "celebrate", "sad", "wave"):
    w(f'                    <StateTransition stateToId="{STATES[name]}" duration="120">')
    w(f'                        <TransitionTriggerCondition inputId="{INPUTS[name]}"/>')
    w('                    </StateTransition>')
w('                </AnyState>')
w('                <ExitState x="900" y="-160"/>')
w(f'                <EntryState x="-200" y="0"><StateTransition stateToId="{STATES[PREVIEW]}"/></EntryState>')
positions = {"idle": (160, 0), "happy": (400, -80), "celebrate": (640, -80), "sad": (400, 80),
             "wave": (640, 80), "thinking": (160, 200), "talking": (400, 200), "listening": (640, 200)}
for name, sid in STATES.items():
    x, y = positions[name]
    reset = ' reset="true"' if name != "idle" else ""
    w(f'                <AnimationState x="{x}" y="{y}" animationId="{ANIM_IDS[name]}"{reset} id="{sid}">')
    if name == "idle":
        for flag in ("thinking", "talking"):
            w(f'                    <StateTransition stateToId="{STATES[flag]}" duration="200">')
            w(f'                        <TransitionBoolCondition inputId="{INPUTS[flag]}" opValue="equal"/>')
            w('                    </StateTransition>')
    elif name in ("thinking", "talking"):
        w(f'                    <StateTransition stateToId="{STATES["idle"]}" duration="250">')
        w(f'                        <TransitionBoolCondition inputId="{INPUTS[name]}" opValue="notEqual"/>')
        w('                    </StateTransition>')
    else:
        w(f'                    <StateTransition stateToId="{STATES["idle"]}" duration="300" enableExitTime="true" exitTimeIsPercetange="true" exitTime="100"/>')
    w('                </AnimationState>')
w('            </StateMachineLayer>')
w('        </StateMachine>')

body = [f'<Node x="240" y="682" name="Root" id="{IDS["root"]}">',
        f'    <Node x="0" y="-236" name="Head" id="{IDS["head"]}">']
body += indent(face(), 8)
body += ['        <Image x="0" y="-146" scaleX="1.07" scaleY="1.07" assetId="0:900" name="Head plate"/>']
body += indent(antenna(), 8)
body += ['    </Node>',
         '    <Image x="0" y="-158" scaleX="0.655" scaleY="0.655" assetId="0:901" name="Torso"/>',
         f'    <Node x="82" y="-218" name="Arm R" id="{IDS["armR"]}">',
         '        <Image x="39" y="41" scaleX="0.573" scaleY="0.573" assetId="0:902" name="Arm R image"/>',
         '    </Node>',
         f'    <Node x="-96" y="-218" name="Arm L" id="{IDS["armL"]}">',
         '        <Image x="0" y="59" scaleX="0.472" scaleY="0.472" assetId="0:903" name="Arm L image"/>',
         '    </Node>',
         f'    <Node x="-42" y="-108" name="Boot L" id="{IDS["bootL"]}">',
         '        <Image x="0" y="49" scaleX="0.414" scaleY="0.414" assetId="0:904" name="Boot L image"/>',
         '    </Node>',
         f'    <Node x="40" y="-108" name="Boot R" id="{IDS["bootR"]}">',
         '        <Image x="0" y="49" scaleX="0.414" scaleY="0.414" assetId="0:905" name="Boot R image"/>',
         '    </Node>',
         '</Node>']
body += shape("Shadow", 240, 686, ellipse(172, 16), fill("302A1F6B"), IDS["shadow"])
for line in body:
    w("        " + line)

for anim in ANIMS:
    out.extend(animation(*anim))
w('    </Artboard>')
for aid, part in [("0:900", "head_plate"), ("0:901", "torso"), ("0:902", "arm_right"),
                  ("0:903", "arm_left"), ("0:904", "boot_left"), ("0:905", "boot_right")]:
    w(f'    <ImageAsset file="img/{part}.png" name="{part}" id="{aid}"/>')
w('</Rive>')

import json
Path(__file__).with_name("ilmo_motion.json").write_text(json.dumps({"fps": FPS, "eases": EASES, "rest": {f"{o}.{p}": v for (o, p), v in REST.items()} | {f"{s}.opacity": v for s, v in SWITCH_REST.items()}, "clips": EXPORT}, ensure_ascii=False), encoding="utf8")
Path(__file__).with_name("ilmo").joinpath("scene.rml").write_text("\n".join(out) + "\n", encoding="utf8")
print("wrote", len(out), "lines")

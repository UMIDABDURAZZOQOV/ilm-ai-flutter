import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'ilmo_motion.dart';

enum IlmoActivity {
  greeting,
  listening,
  thinking,
  explaining,
  encouraging,
  success,
  celebrating,
}

/// Ilmo, animated: the original ILM AI body parts, bendable arms, and a vector
/// face and antenna, played from motion authored in Rive (ilmo_motion.json).
/// No image processing happens per frame, and only this canvas repaints.
class IlmoRig extends StatefulWidget {
  const IlmoRig({
    super.key,
    required this.activity,
    this.staticProgress = 1,
    this.motion,
    this.idle,
    required this.size,
    required this.fallback,
    this.onReady,
  });
  final IlmoActivity activity;
  final double staticProgress, size;
  final Animation<double>? motion;

  /// Looping 0..1 phase for the settled "alive" state (breathing, blinks).
  final Animation<double>? idle;
  double get progress => motion?.value ?? staticProgress;
  final Widget fallback;
  final VoidCallback? onReady;

  static const atlasAsset = 'assets/mascot/ilmo_rig_v1.png';
  static const plateAsset = 'assets/mascot/ilmo_head_plate.png';

  /// Length of the reaction for [activity] at 60 fps.
  static Duration reactionDuration(IlmoActivity activity) {
    final clip = IlmoMotion.cached?.clips[IlmoRigPainter.clipFor(activity)];
    if (clip == null) return const Duration(milliseconds: 1800);
    return Duration(milliseconds: (clip.frames / 60 * 1000).round());
  }

  @override
  State<IlmoRig> createState() => _IlmoRigState();
}

class _IlmoRigState extends State<IlmoRig> {
  final _streams = <ImageStream?>[null, null];
  final _images = <ImageInfo?>[null, null];
  final _listeners = <ImageStreamListener>[];
  IlmoMotion? _motion = IlmoMotion.cached;
  bool _announced = false;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < 2; i++) {
      _listeners.add(
        ImageStreamListener(
          (info, _) {
            if (!mounted) {
              info.dispose();
              return;
            }
            setState(() {
              _images[i]?.dispose();
              _images[i] = info;
            });
            _announce();
          },
          onError: (Object error, StackTrace? stack) {
            if (!mounted) return;
            setState(() {
              _images[i]?.dispose();
              _images[i] = null;
            });
          },
        ),
      );
    }
    if (_motion == null) {
      IlmoMotion.load().then((motion) {
        if (!mounted) return;
        setState(() => _motion = motion);
        _announce();
      }, onError: (Object _) {});
    }
  }

  bool get _ready => _motion != null && _images.every((i) => i != null);

  void _announce() {
    if (_announced || !_ready) return;
    _announced = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    const assets = [IlmoRig.atlasAsset, IlmoRig.plateAsset];
    for (var i = 0; i < 2; i++) {
      final stream = AssetImage(
        assets[i],
      ).resolve(createLocalImageConfiguration(context));
      if (_streams[i]?.key == stream.key) continue;
      _streams[i]?.removeListener(_listeners[i]);
      _streams[i] = stream..addListener(_listeners[i]);
    }
  }

  @override
  void dispose() {
    for (var i = 0; i < 2; i++) {
      _streams[i]?.removeListener(_listeners[i]);
      _images[i]?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: !_ready
        ? widget.fallback
        : CustomPaint(
            painter: IlmoRigPainter(
              _images[0]!.image,
              widget.activity,
              widget.staticProgress,
              plate: _images[1]!.image,
              data: _motion!,
              motion: widget.motion,
              idle: widget.idle,
            ),
          ),
  );
}

class IlmoRigPainter extends CustomPainter {
  IlmoRigPainter(
    this.atlas,
    this.activity,
    this.progress, {
    required this.plate,
    required this.data,
    this.motion,
    this.idle,
  }) : super(repaint: Listenable.merge([?motion, ?idle]));
  final ui.Image atlas, plate;
  final IlmoMotion data;
  final IlmoActivity activity;
  final double progress;
  final Animation<double>? motion;
  final Animation<double>? idle;

  /// Body parts in the original atlas.
  static const parts = <Rect>[
    Rect.fromLTRB(0, 27, 314, 397), // neutral head (outline reference)
    Rect.fromLTRB(329, 104, 622, 384), // torso
    Rect.fromLTRB(697, 78, 858, 396), // left arm
    Rect.fromLTRB(997, 76, 1217, 287), // right arm
    Rect.fromLTRB(46, 502, 249, 785), // left boot
    Rect.fromLTRB(375, 502, 579, 784), // right boot
  ];

  static String clipFor(IlmoActivity activity) => switch (activity) {
    IlmoActivity.greeting => 'wave',
    IlmoActivity.listening => 'listening',
    IlmoActivity.thinking => 'thinking',
    IlmoActivity.explaining => 'talking',
    IlmoActivity.encouraging => 'sad',
    IlmoActivity.success => 'happy',
    IlmoActivity.celebrating => 'celebrate',
  };

  /// The frame that shows a reaction when nothing animates (reduced motion,
  /// tests, static screens): the expression, grounded and inside the box.
  static double poseFrame(String clip) => switch (clip) {
    'happy' => 60,
    'celebrate' => 98,
    'sad' => 86,
    'wave' => 40,
    'listening' => 60,
    'talking' => 6,
    _ => 0,
  };

  Map<String, double> _values() {
    final name = clipFor(activity);
    final clip = data.clips[name]!;
    final t = (motion?.value ?? progress).clamp(0.0, 1.0);
    final Map<String, double> sampled;
    if (t >= 1 && !clip.loop) {
      final idleClip = data.clips['idle']!;
      sampled = idle != null
          ? idleClip.sample(idle!.value * idleClip.frames)
          : clip.sample(poseFrame(name));
    } else {
      sampled = clip.sample(t * clip.frames);
    }
    return {...data.rest, ...sampled};
  }

  static const _navy = Color(0xFF2B1F66);
  static const _mouth = Color(0xFF5B1530);
  static const _tongue = Color(0xFFF0707F);

  @override
  void paint(Canvas canvas, Size size) {
    final v = _values();
    double at(String name) => v[name] ?? 0;
    canvas.save();
    // Same stage and scale as before: the artboard is the old 240x360 stage
    // doubled with 100 units of headroom above it.
    final stage = math.min(size.width / 248, size.height / 360);
    final scale = stage / 2;
    canvas.translate(
      (size.width - 480 * scale) / 2,
      (size.height - 720 * scale) / 2 + 12 * scale,
    );
    canvas.scale(scale);

    final sprite = Paint()..filterQuality = FilterQuality.medium;
    void part(int index, Offset center, double s) {
      final src = parts[index];
      canvas.drawImageRect(
        atlas,
        src,
        Rect.fromCenter(
          center: center,
          width: src.width * s,
          height: src.height * s,
        ),
        sprite,
      );
    }

    // Ground shadow.
    canvas.save();
    canvas.translate(240, 686);
    canvas.scale(at('shadow.scaleX'), 1);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 172, height: 16),
      Paint()..color = const Color(0x302A1F6B),
    );
    canvas.restore();

    canvas.translate(240, at('root.y'));
    canvas.scale(at('root.scaleX'), at('root.scaleY'));

    void node(Offset at, double rotation, void Function() draw) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(rotation);
      draw();
      canvas.restore();
    }

    // Back to front: boots, arms, torso, head.
    node(
      const Offset(40, -108),
      at('bootR.rotation'),
      () => part(5, const Offset(0, 49), .414),
    );
    node(
      const Offset(-42, -108),
      at('bootL.rotation'),
      () => part(4, const Offset(0, 49), .414),
    );
    node(
      const Offset(-96, -218),
      at('armL.rotation'),
      () => _bentArm(
        canvas,
        parts[2],
        const Offset(0, 59),
        .472,
        at('bendL.value'),
        elbow: const Offset(78, 168),
        weight: (p) => _smooth(140, 205, p.dy),
      ),
    );
    node(
      const Offset(82, -218),
      at('armR.rotation'),
      () => _bentArm(
        canvas,
        parts[3],
        const Offset(39, 41),
        .573,
        at('bendR.value'),
        elbow: const Offset(92, 158),
        weight: (p) => _smooth(92, 140, p.dx),
      ),
    );
    part(1, const Offset(0, -158), .655);

    node(Offset(0, at('head.y')), at('head.rotation'), () {
      canvas.save();
      canvas.translate(0, -146);
      canvas.scale(1.07);
      _antenna(canvas, at);
      canvas.drawImageRect(
        plate,
        Rect.fromLTWH(0, 0, plate.width.toDouble(), plate.height.toDouble()),
        Rect.fromCenter(
          center: Offset.zero,
          width: plate.width.toDouble(),
          height: plate.height.toDouble(),
        ),
        sprite,
      );
      _face(canvas, at);
      canvas.restore();
    });
    canvas.restore();
  }

  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// Draws one arm image over a grid mesh whose far half turns about the
  /// elbow, so the sleeve bends smoothly instead of breaking.
  void _bentArm(
    Canvas canvas,
    Rect src,
    Offset center,
    double scale,
    double bend, {
    required Offset elbow,
    required double Function(Offset) weight,
  }) {
    const cols = 10, rows = 10;
    final positions = Float32List(cols * rows * 2);
    final uvs = Float32List(cols * rows * 2);
    final w = src.width, h = src.height;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final p = Offset(w * c / (cols - 1), h * r / (rows - 1));
        final a = bend * weight(p);
        final d = p - elbow;
        final q =
            elbow +
            Offset(
              d.dx * math.cos(a) - d.dy * math.sin(a),
              d.dx * math.sin(a) + d.dy * math.cos(a),
            );
        final i = (r * cols + c) * 2;
        positions[i] = center.dx + (q.dx - w / 2) * scale;
        positions[i + 1] = center.dy + (q.dy - h / 2) * scale;
        uvs[i] = src.left + p.dx;
        uvs[i + 1] = src.top + p.dy;
      }
    }
    final indices = <int>[];
    for (var r = 0; r < rows - 1; r++) {
      for (var c = 0; c < cols - 1; c++) {
        final i = r * cols + c;
        indices.addAll([i, i + 1, i + cols, i + 1, i + cols + 1, i + cols]);
      }
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: uvs,
      indices: Uint16List.fromList(indices),
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..shader = ImageShader(
          atlas,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
        ),
    );
    vertices.dispose();
  }

  void _antenna(Canvas canvas, double Function(String) at) {
    canvas.save();
    canvas.translate(1, -71);
    canvas.rotate(at('antenna.rotation'));
    // Glow behind everything, breathing in size and strength.
    final glow = at('glow.opacity').clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(0, -50);
    canvas.scale(at('glow.scaleX'), at('glow.scaleY'));
    canvas.drawCircle(
      Offset.zero,
      52,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          52,
          [
            Color.fromRGBO(92, 240, 230, .835 * glow),
            Color.fromRGBO(92, 240, 230, .54 * glow),
            Color.fromRGBO(92, 240, 230, .19 * glow),
            const Color(0x005CF0E6),
          ],
          const [0, .42, .7, 1],
        ),
    );
    canvas.restore();
    final stem = Rect.fromCenter(
      center: const Offset(0, -14),
      width: 13,
      height: 34,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(stem, const Radius.circular(6)),
      Paint()
        ..shader = ui.Gradient.linear(
          stem.centerLeft,
          stem.centerRight,
          const [Color(0xFF33D6CB), Color(0xFF1BA9A2), Color(0xFF0F7E7B)],
          const [0, .6, 1],
        ),
    );
    canvas.drawCircle(
      const Offset(0, -50),
      26,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-8, -59),
          36,
          const [
            Color(0xFFE9FFFD),
            Color(0xFF63F0E3),
            Color(0xFF1FC1B8),
            Color(0xFF13958F),
          ],
          const [0, .38, .8, 1],
        ),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-9, -61), width: 15, height: 9),
      Paint()..color = const Color(0xD9FFFFFF),
    );
    canvas.restore();
  }

  /// A smooth stroke through a middle point with horizontal handles.
  static Path _arc(Offset a, Offset m, Offset b, double handle) => Path()
    ..moveTo(a.dx, a.dy)
    ..cubicTo(a.dx, a.dy, m.dx - handle, m.dy, m.dx, m.dy)
    ..cubicTo(m.dx + handle, m.dy, b.dx, b.dy, b.dx, b.dy);

  static Paint _line(double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _navy;

  static Path _star(double outer, double inner) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = -math.pi / 2 + i * math.pi / 4;
      final r = i.isEven ? outer : inner;
      final p = Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  void _face(Canvas canvas, double Function(String) at) {
    bool on(String s) => at('$s.opacity') > .5;
    // Brows.
    for (final (side, x) in [('L', -50.5), ('R', 64.5)]) {
      canvas.save();
      canvas.translate(x, at('brow$side.y'));
      canvas.rotate(at('brow$side.rotation'));
      canvas.drawPath(
        _arc(const Offset(-13, 4), const Offset(0, -3), const Offset(13, 4), 7),
        _line(6.5),
      );
      canvas.restore();
    }
    // Eyes.
    for (final (side, pos) in [
      ('L', const Offset(-48, 83.5)),
      ('R', const Offset(61.5, 84)),
    ]) {
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.scale(at('eye$side.scaleX'), at('eye$side.scaleY'));
      canvas.save();
      canvas.translate(at('look$side.x'), at('look$side.y'));
      if (on('iris$side')) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 46, height: 57),
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(0, 5),
              31,
              const [
                Color(0xFF1A1148),
                Color(0xFF261C6A),
                Color(0xFF3A2E92),
                Color(0xFF5B4DC2),
              ],
              const [0, .5, .82, 1],
            ),
        );
      }
      final white = Paint()..color = Colors.white;
      if (on('hi$side')) {
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(-9, -13), width: 14, height: 16),
          white,
        );
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(9, 12), width: 6.5, height: 6.5),
          Paint()..color = const Color(0xEEFFFFFF),
        );
      }
      if (on('star$side')) {
        canvas.drawPath(_star(10, 3.2).shift(const Offset(-8, -11)), white);
      }
      canvas.restore();
      if (on('arc$side')) {
        canvas.drawPath(
          _arc(
            const Offset(-17, 11),
            const Offset(0, -5),
            const Offset(17, 11),
            10,
          ),
          _line(7),
        );
      }
      canvas.restore();
    }
    // Mouth.
    canvas.save();
    canvas.translate(at('mouth.x'), at('mouth.y'));
    canvas.scale(at('mouth.scaleX'), at('mouth.scaleY'));
    if (on('smile')) {
      canvas.drawPath(
        _arc(const Offset(-17, -4), const Offset(0, 6), const Offset(17, -4), 9),
        _line(5.5),
      );
    }
    if (on('grin')) {
      final open = Path()
        ..moveTo(-16, -6)
        ..lineTo(16, -6)
        ..quadraticBezierTo(21, -6, 20.5, -1.5)
        ..cubicTo(19, 6, 12, 16, 0, 16)
        ..cubicTo(-12, 16, -19, 6, -20.5, -1.5)
        ..quadraticBezierTo(-21, -6, -16, -6)
        ..close();
      canvas.drawPath(open, Paint()..color = _mouth);
      canvas.save();
      canvas.clipPath(open);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 11.5), width: 22, height: 12),
        Paint()..color = _tongue,
      );
      canvas.restore();
    }
    if (on('oh')) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 2), width: 14, height: 17),
        Paint()..color = _mouth,
      );
    }
    if (on('frown')) {
      canvas.drawPath(
        _arc(const Offset(-15, 7), const Offset(0, -2), const Offset(15, 7), 8),
        _line(5.5),
      );
    }
    if (on('flat')) {
      canvas.drawPath(
        _arc(const Offset(-10, 1), const Offset(0, -1), const Offset(10, 2), 5),
        _line(5.5),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(IlmoRigPainter old) =>
      old.atlas != atlas ||
      old.plate != plate ||
      old.data != data ||
      old.activity != activity ||
      old.motion != motion ||
      old.idle != idle ||
      old.progress != progress;
}

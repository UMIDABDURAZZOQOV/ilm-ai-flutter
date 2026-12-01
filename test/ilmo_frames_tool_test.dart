import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/widgets/ilmo_motion.dart';
import 'package:ilm_ai_flutter/core/widgets/ilmo_rig.dart';

/// Review tool, not a check: with `ILMO_FRAMES=<dir>` it writes every frame of
/// every Ilmo reaction as PNGs (30 fps) for a preview video. Skipped otherwise.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['ILMO_FRAMES'];

  test('render Ilmo review frames', () async {
    Future<ui.Image> image(String asset) async {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return (await codec.getNextFrame()).image;
    }

    final atlas = await image(IlmoRig.atlasAsset);
    final plate = await image(IlmoRig.plateAsset);
    final motion = IlmoMotion.parse(
      await rootBundle.loadString(IlmoMotion.asset),
    );
    final dir = Directory(out!)..createSync(recursive: true);
    const sequence = [
      (IlmoActivity.greeting, 'wave'),
      (null, 'idle'),
      (IlmoActivity.success, 'happy'),
      (IlmoActivity.listening, 'listening'),
      (IlmoActivity.thinking, 'thinking'),
      (IlmoActivity.explaining, 'talking'),
      (IlmoActivity.encouraging, 'sad'),
      (IlmoActivity.celebrating, 'celebrate'),
      (null, 'idle'),
    ];
    var n = 0;
    final labels = StringBuffer();
    for (final (activity, clip) in sequence) {
      final frames = motion.clips[clip]!.frames;
      for (var f = 0.0; f < frames; f += 2) {
        final painter = activity == null
            ? IlmoRigPainter(
                atlas,
                IlmoActivity.success,
                1,
                plate: plate,
                data: motion,
                idle: AlwaysStoppedAnimation(f / frames),
              )
            : IlmoRigPainter(
                atlas,
                activity,
                0,
                plate: plate,
                data: motion,
                motion: AlwaysStoppedAnimation(f / frames),
              );
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xFFF7F5FF), ui.BlendMode.src);
        painter.paint(canvas, const ui.Size(496, 720));
        final picture = recorder.endRecording();
        final frame = await picture.toImage(496, 720);
        final png = await frame.toByteData(format: ui.ImageByteFormat.png);
        File(
          '${dir.path}/${n.toString().padLeft(5, '0')}.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
        labels.writeln(clip);
        frame.dispose();
        picture.dispose();
        n++;
      }
    }
    File('${dir.path}/labels.txt').writeAsStringSync(labels.toString());
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 10)));
}

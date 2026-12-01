import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/widgets/ilmo_motion.dart';
import 'package:ilm_ai_flutter/core/widgets/ilmo_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every Ilmo activity keeps visible pixels inside its allocated box',
    () async {
      Future<ui.Image> image(String asset) async {
        final data = await rootBundle.load(asset);
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(),
        );
        addTearDown(codec.dispose);
        final frame = (await codec.getNextFrame()).image;
        addTearDown(frame.dispose);
        return frame;
      }

      final atlas = await image(IlmoRig.atlasAsset);
      final plate = await image(IlmoRig.plateAsset);
      final motion = IlmoMotion.parse(
        await rootBundle.loadString(IlmoMotion.asset),
      );
      const padding = 48;
      const extent = 240;
      const canvasExtent = extent + padding * 2;
      final violations = <String>[];
      // Reaction frames, then the settled idle loop (breath, sway, blink).
      final cases = [
        for (final activity in IlmoActivity.values) ...[
          for (var frame = 0; frame <= 40; frame++)
            (activity, frame / 40, null as double?),
          for (var frame = 0; frame < 40; frame++)
            (activity, 1.0, frame / 40),
          (activity, 1.0, -1.0), // static pose, no idle loop
        ],
      ];
      for (final (activity, progress, idlePhase) in cases) {
        final frame = idlePhase == null
            ? 'reaction ${progress.toStringAsFixed(2)}'
            : idlePhase < 0
            ? 'static pose'
            : 'idle ${idlePhase.toStringAsFixed(2)}';
        {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder)
            ..translate(padding.toDouble(), padding.toDouble());
          // Intentionally no clipping: a clipped widget would hide this defect.
          IlmoRigPainter(
            atlas,
            activity,
            progress,
            plate: plate,
            data: motion,
            idle: idlePhase == null || idlePhase < 0
                ? null
                : AlwaysStoppedAnimation(idlePhase),
          ).paint(canvas, const ui.Size.square(240));
          final picture = recorder.endRecording();
          final image = await picture.toImage(canvasExtent, canvasExtent);
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var outside = 0;
          var visible = 0;
          var minX = canvasExtent, minY = canvasExtent, maxX = 0, maxY = 0;
          for (var y = 0; y < canvasExtent; y++) {
            for (var x = 0; x < canvasExtent; x++) {
              if (pixels.getUint8((y * canvasExtent + x) * 4 + 3) == 0) {
                continue;
              }
              visible++;
              if (x < minX) minX = x;
              if (y < minY) minY = y;
              if (x > maxX) maxX = x;
              if (y > maxY) maxY = y;
              if (x < padding ||
                  y < padding ||
                  x >= padding + extent ||
                  y >= padding + extent) {
                outside++;
              }
            }
          }
          image.dispose();
          picture.dispose();
          expect(
            visible,
            greaterThan(100),
            reason: '${activity.name} frame $frame must actually render',
          );
          if (outside > 0) {
            violations.add(
              '${activity.name} frame $frame: $outside outside pixels; '
              'bounds ${minX - padding},${minY - padding} to ${maxX - padding},${maxY - padding}',
            );
          }
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    },
  );
}

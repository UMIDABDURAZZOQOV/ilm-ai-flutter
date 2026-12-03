import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'math_text.dart';
import 'textbook_picture.dart';

/// Draws a Matematika lesson figure from its JSON spec.
///
/// Figures are data, never images: the lesson files describe a number line,
/// fraction model, place-value chart, table, bar chart, function graph,
/// geometry drawing or a solid built from unit cubes, and the app paints it in the current theme. The same
/// specs are produced by Ilmo's AI explanations, so the tutor can draw too.
/// Unknown kinds render nothing rather than failing the lesson.
class MathFigure extends StatelessWidget {
  const MathFigure(this.spec, {super.key, this.maxHeight = 260});

  final Map<String, dynamic> spec;
  final double maxHeight;

  static const kinds = {
    'number_line',
    'fraction_model',
    'place_value',
    'table',
    'bar_chart',
    'graph',
    'geometry',
    'cubes',
    'image',
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!.colors;
    _labelFont = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    final kind = spec['kind'];
    final Widget body = switch (kind) {
      'number_line' => _canvas(_NumberLinePainter(spec, colors), 96),
      'fraction_model' => _canvas(
        _FractionPainter(spec, colors),
        spec['shape'] == 'circle' ? 170 : 72,
      ),
      'bar_chart' => _canvas(_BarChartPainter(spec, colors), maxHeight),
      'graph' => _canvas(_GraphPainter(spec, colors), maxHeight),
      'geometry' => _canvas(_GeometryPainter(spec, colors), maxHeight),
      'cubes' => _canvas(_CubesPainter(spec, colors), math.min(maxHeight, 220)),
      'place_value' => _PlaceValue(spec: spec, colors: colors),
      'table' => _MathTable(spec: spec, colors: colors),
      'image' => TextbookPicture(spec: spec, maxHeight: 380),
      _ => const SizedBox.shrink(),
    };
    if (!kinds.contains(kind)) return body;
    final caption = spec['caption'] ?? spec['title'];
    final legend = kind == 'graph' ? _graphLegend(colors) : null;
    return Semantics(
      label: caption is String ? plainMath(caption) : null,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            body,
            ?legend,
            if (caption is String && caption.isNotEmpty) ...[
              const SizedBox(height: 8),
              MathText(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: colors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _canvas(CustomPainter painter, double height) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: painter),
  );

  Widget? _graphLegend(ThemeColors colors) {
    final functions = (spec['functions'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final labelled = [
      for (var i = 0; i < functions.length; i++)
        if (functions[i]['label'] is String)
          (i, functions[i]['label'] as String),
    ];
    if (labelled.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 14,
        runSpacing: 4,
        children: [
          for (final (index, label) in labelled)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _seriesColor(index, colors),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                MathText(
                  label,
                  style: TextStyle(fontSize: 14, color: colors.text),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

Color _seriesColor(int index, ThemeColors colors) {
  final palette = [
    colors.primary,
    BrandPalette.accentOrange,
    BrandPalette.turquoise,
    colors.error,
  ];
  return palette[index % palette.length];
}

double _num(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? fallback;

/// Groups digits like the textbooks: 1000000 → "1 000 000".
String _spaced(num value) {
  final negative = value < 0;
  final abs = value.abs();
  final whole = abs.truncate();
  final digits = whole.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  var text = buffer.toString();
  if (abs != whole) {
    final fraction = abs.toString().split('.').last;
    text = '$text,$fraction';
  }
  return negative ? '−$text' : text;
}

/// Font for text painted on canvases; set from the theme on every build.
String? _labelFont;

void _label(
  Canvas canvas,
  String text,
  Offset at, {
  required Color color,
  double size = 12,
  FontWeight weight = FontWeight.w600,
  Alignment align = Alignment.center,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: plainMath(text),
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: weight,
        fontFamily: _labelFont,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = at.dx - painter.width * (align.x + 1) / 2;
  final dy = at.dy - painter.height * (align.y + 1) / 2;
  painter.paint(canvas, Offset(dx, dy));
}

void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
  const dash = 6.0, gap = 5.0;
  final length = (b - a).distance;
  if (length < 1e-6) return;
  final unit = (b - a) / length;
  for (var t = 0.0; t < length; t += dash + gap) {
    canvas.drawLine(a + unit * t, a + unit * math.min(t + dash, length), paint);
  }
}

class _NumberLinePainter extends CustomPainter {
  _NumberLinePainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final min = _num(spec['min']);
    final max = _num(spec['max'], 10);
    final step = _num(spec['step'], 1);
    if (max <= min || step <= 0) return;
    const pad = 22.0;
    final y = size.height * 0.42;
    double x(double v) =>
        pad + (v - min) / (max - min) * (size.width - 2 * pad);
    final line = Paint()
      ..color = colors.text
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final span
        in (spec['highlight'] as List? ?? const []).whereType<Map>()) {
      canvas.drawLine(
        Offset(x(_num(span['from'])), y),
        Offset(x(_num(span['to'], max)), y),
        Paint()
          ..color = BrandPalette.turquoise.withValues(alpha: 0.55)
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawLine(Offset(pad - 8, y), Offset(size.width - pad + 8, y), line);
    final arrow = Path()
      ..moveTo(size.width - pad + 14, y)
      ..lineTo(size.width - pad + 4, y - 5)
      ..lineTo(size.width - pad + 4, y + 5)
      ..close();
    canvas.drawPath(arrow, Paint()..color = colors.text);
    final ticks = ((max - min) / step).round();
    // Label every n-th tick so the longest label never touches its neighbour.
    final longest = [min, max].map((v) => _spaced(v).length).reduce(math.max);
    final spacing = (size.width - 2 * pad) / math.max(ticks, 1);
    final stride = math.max(1, (longest * 6.2 / spacing).ceil());
    for (var i = 0; i <= ticks && i <= 200; i++) {
      final value = min + i * step;
      final px = x(value);
      canvas.drawLine(Offset(px, y - 6), Offset(px, y + 6), line);
      if (i % stride == 0 || i == ticks && ticks % stride == 0) {
        _label(
          canvas,
          _spaced(value),
          Offset(px, y + 18),
          color: colors.textSecondary,
          size: ticks > 6 ? 9.5 : 11,
        );
      }
    }
    for (final mark in (spec['marks'] as List? ?? const []).whereType<Map>()) {
      final px = x(_num(mark['value']));
      canvas.drawCircle(Offset(px, y), 6, Paint()..color = colors.primary);
      canvas.drawCircle(
        Offset(px, y),
        6,
        Paint()
          ..color = colors.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final label = mark['label'];
      if (label is String) {
        _label(
          canvas,
          label,
          Offset(px, y - 20),
          color: colors.primary,
          size: 12,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_NumberLinePainter old) =>
      old.spec != spec || old.colors != colors;
}

class _FractionPainter extends CustomPainter {
  _FractionPainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final parts = _num(spec['parts'], 1).round().clamp(1, 24);
    final shaded = _num(spec['shaded']).round().clamp(0, parts);
    final fill = Paint()..color = colors.primary.withValues(alpha: 0.85);
    final empty = Paint()..color = colors.card;
    final edge = Paint()
      ..color = colors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    if (spec['shape'] == 'circle') {
      final radius = math.min(size.width, size.height) / 2 - 6;
      final center = size.center(Offset.zero);
      final rect = Rect.fromCircle(center: center, radius: radius);
      final sweep = 2 * math.pi / parts;
      for (var i = 0; i < parts; i++) {
        final start = -math.pi / 2 + i * sweep;
        canvas.drawArc(rect, start, sweep, true, i < shaded ? fill : empty);
        canvas.drawArc(rect, start, sweep, true, edge);
      }
      return;
    }
    final width = math.min(size.width - 8, 360.0);
    final left = (size.width - width) / 2;
    final cell = width / parts;
    final top = (size.height - 44) / 2;
    for (var i = 0; i < parts; i++) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left + i * cell, top, cell, 44),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, i < shaded ? fill : empty);
      canvas.drawRRect(rect, edge);
    }
  }

  @override
  bool shouldRepaint(_FractionPainter old) =>
      old.spec != spec || old.colors != colors;
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final bars = (spec['bars'] as List? ?? const []).whereType<Map>().toList();
    if (bars.isEmpty) return;
    final top = bars.map((b) => _num(b['value'])).reduce(math.max);
    if (top <= 0) return;
    const left = 8.0, bottom = 26.0, head = 18.0;
    final chartHeight = size.height - bottom - head;
    final slot = (size.width - left) / bars.length;
    final barWidth = math.min(slot * 0.6, 56.0);
    final axis = Paint()
      ..color = colors.border
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width, size.height - bottom),
      axis,
    );
    for (var i = 0; i < bars.length; i++) {
      final value = _num(bars[i]['value']);
      final h = value / top * chartHeight;
      final cx = left + slot * (i + 0.5);
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barWidth / 2, size.height - bottom - h, barWidth, h),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(rect, Paint()..color = _seriesColor(i, colors));
      _label(
        canvas,
        _spaced(value),
        Offset(cx, size.height - bottom - h - 9),
        color: colors.text,
        size: 11,
      );
      _label(
        canvas,
        '${bars[i]['label'] ?? ''}',
        Offset(cx, size.height - bottom / 2),
        color: colors.textSecondary,
        size: 10.5,
        weight: FontWeight.w500,
      );
    }
  }

  @override
  bool shouldRepaint(_BarChartPainter old) =>
      old.spec != spec || old.colors != colors;
}

class _GraphPainter extends CustomPainter {
  _GraphPainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final xr = (spec['x_range'] as List?) ?? const [-5, 5];
    final yr = (spec['y_range'] as List?) ?? const [-5, 5];
    final x0 = _num(xr[0], -5), x1 = _num(xr[1], 5);
    final y0 = _num(yr[0], -5), y1 = _num(yr[1], 5);
    if (x1 <= x0 || y1 <= y0) return;
    const pad = 10.0;
    final w = size.width - 2 * pad, h = size.height - 2 * pad;
    Offset at(double x, double y) =>
        Offset(pad + (x - x0) / (x1 - x0) * w, pad + (y1 - y) / (y1 - y0) * h);
    final grid = Paint()
      ..color = colors.border.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    final xStep = _niceStep(x1 - x0), yStep = _niceStep(y1 - y0);
    for (var x = (x0 / xStep).ceil() * xStep; x <= x1; x += xStep) {
      canvas.drawLine(at(x, y0), at(x, y1), grid);
    }
    for (var y = (y0 / yStep).ceil() * yStep; y <= y1; y += yStep) {
      canvas.drawLine(at(x0, y), at(x1, y), grid);
    }
    final axis = Paint()
      ..color = colors.text
      ..strokeWidth = 1.8;
    final ax = 0.0.clamp(x0, x1), ay = 0.0.clamp(y0, y1);
    canvas.drawLine(at(x0, ay), at(x1, ay), axis);
    canvas.drawLine(at(ax, y0), at(ax, y1), axis);
    _label(
      canvas,
      'x',
      at(x1, ay) + const Offset(-6, -10),
      color: colors.textSecondary,
    );
    _label(
      canvas,
      'y',
      at(ax, y1) + const Offset(10, 6),
      color: colors.textSecondary,
    );
    for (var x = (x0 / xStep).ceil() * xStep; x <= x1; x += xStep) {
      if (x.abs() < 1e-9) continue;
      _label(
        canvas,
        _trim(x),
        at(x, ay) + const Offset(0, 10),
        color: colors.textMuted,
        size: 10,
      );
    }
    for (var y = (y0 / yStep).ceil() * yStep; y <= y1; y += yStep) {
      if (y.abs() < 1e-9) continue;
      _label(
        canvas,
        _trim(y),
        at(ax, y) + const Offset(-10, 0),
        color: colors.textMuted,
        size: 10,
      );
    }
    _label(
      canvas,
      '0',
      at(ax, ay) + const Offset(-8, 9),
      color: colors.textMuted,
      size: 10,
    );

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(pad, pad, w, h));
    final functions = (spec['functions'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    for (var i = 0; i < functions.length; i++) {
      final expr = MathExpression.tryParse('${functions[i]['expr'] ?? ''}');
      if (expr == null) continue;
      final path = Path();
      var drawing = false;
      double? lastY;
      const samples = 400;
      for (var s = 0; s <= samples; s++) {
        final x = x0 + (x1 - x0) * s / samples;
        final y = expr.evaluate({'x': x});
        final jump = lastY != null && (y - lastY).abs() > (y1 - y0) * 2;
        if (!y.isFinite || jump) {
          drawing = false;
          lastY = y.isFinite ? y : null;
          continue;
        }
        final p = at(x, y.clamp(y0 - (y1 - y0), y1 + (y1 - y0)));
        if (drawing) {
          path.lineTo(p.dx, p.dy);
        } else {
          path.moveTo(p.dx, p.dy);
          drawing = true;
        }
        lastY = y;
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = _seriesColor(i, colors)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
    for (final point
        in (spec['points'] as List? ?? const []).whereType<Map>()) {
      final p = at(_num(point['x']), _num(point['y']));
      canvas.drawCircle(p, 5, Paint()..color = BrandPalette.accentOrange);
      final label = point['label'];
      if (label is String) {
        _label(
          canvas,
          label,
          p + const Offset(10, -10),
          color: colors.text,
          size: 12,
        );
      }
    }
  }

  static double _niceStep(double span) {
    final raw = span / 8;
    final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in [1, 2, 5, 10]) {
      if (raw <= m * power) return m * power;
    }
    return 10 * power;
  }

  static String _trim(double v) => v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  bool shouldRepaint(_GraphPainter old) =>
      old.spec != spec || old.colors != colors;
}

class _GeometryPainter extends CustomPainter {
  _GeometryPainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final raw = (spec['points'] as Map? ?? const {});
    final points = <String, Offset>{
      for (final e in raw.entries)
        if (e.value is List && (e.value as List).length == 2)
          '${e.key}': Offset(
            _num((e.value as List)[0]),
            _num((e.value as List)[1]),
          ),
    };
    if (points.isEmpty) return;
    // Fit everything, including circles, into the canvas; y grows upwards.
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    void include(Offset p, [double r = 0]) {
      minX = math.min(minX, p.dx - r);
      maxX = math.max(maxX, p.dx + r);
      minY = math.min(minY, p.dy - r);
      maxY = math.max(maxY, p.dy + r);
    }

    points.values.forEach(include);
    final circles = (spec['circles'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    for (final c in circles) {
      final center = points['${c['center']}'];
      if (center != null) include(center, _num(c['radius']));
    }
    final lengths = (spec['lengths'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    // Length labels sit outside the outline, so they need a wider margin.
    final pad = lengths.isEmpty ? 26.0 : 46.0;
    final spanX = math.max(maxX - minX, 1e-6),
        spanY = math.max(maxY - minY, 1e-6);
    final scale = math.min(
      (size.width - 2 * pad) / spanX,
      (size.height - 2 * pad) / spanY,
    );
    final ox = (size.width - spanX * scale) / 2,
        oy = (size.height - spanY * scale) / 2;
    Offset map(Offset p) => Offset(
      ox + (p.dx - minX) * scale,
      size.height - oy - (p.dy - minY) * scale,
    );

    final stroke = Paint()
      ..color = colors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    for (final polygon
        in (spec['polygons'] as List? ?? const []).whereType<List>()) {
      final vertices = [
        for (final n in polygon)
          if (points['$n'] != null) map(points['$n']!),
      ];
      if (vertices.length < 3) continue;
      final path = Path()..addPolygon(vertices, true);
      canvas.drawPath(
        path,
        Paint()..color = colors.primary.withValues(alpha: 0.14),
      );
      canvas.drawPath(path, stroke);
    }
    // Every drawn line, by point names, to place names clear of them.
    final lines = <(String, String)>[];
    final edgeSteps = <Offset>[];
    for (final polygon
        in (spec['polygons'] as List? ?? const []).whereType<List>()) {
      for (var i = 0; i < polygon.length; i++) {
        final a = '${polygon[i]}', b = '${polygon[(i + 1) % polygon.length]}';
        if (points[a] == null || points[b] == null) continue;
        lines.add((a, b));
        edgeSteps.add(points[b]! - points[a]!);
      }
    }
    for (final segment
        in (spec['segments'] as List? ?? const []).whereType<List>()) {
      if (segment.length != 2) continue;
      final a = points['${segment[0]}'], b = points['${segment[1]}'];
      if (a != null && b != null) {
        canvas.drawLine(map(a), map(b), stroke);
        lines.add(('${segment[0]}', '${segment[1]}'));
      }
    }
    // A box drawn as three visible faces names its back corner but draws no
    // edge to it. Its hidden edges are the visible edges moved onto that
    // corner, so they are drawn dashed, as the textbook does.
    final used = <String>{
      for (final (a, b) in lines) ...[a, b],
      for (final c in circles) '${c['center']}',
      for (final a
          in (spec['angles'] as List? ?? const []).whereType<Map>()) ...[
        '${a['vertex']}',
        '${a['from']}',
        '${a['to']}',
      ],
      for (final l in lengths) ...['${l['from']}', '${l['to']}'],
    };
    final dashed = Paint()
      ..color = colors.textSecondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final corner in points.keys.where((k) => !used.contains(k)).toList()) {
      final p = points[corner]!;
      for (final other in points.entries) {
        if (other.key == corner) continue;
        final step = other.value - p;
        final hidden = edgeSteps.any(
          (e) => (e - step).distance < 1e-6 || (e + step).distance < 1e-6,
        );
        if (hidden && !lines.contains((corner, other.key))) {
          _dashedLine(canvas, map(p), map(other.value), dashed);
          lines.add((corner, other.key));
        }
      }
    }
    for (final c in circles) {
      final center = points['${c['center']}'];
      if (center == null) continue;
      canvas.drawCircle(map(center), _num(c['radius']) * scale, stroke);
    }
    for (final angle
        in (spec['angles'] as List? ?? const []).whereType<Map>()) {
      final v = points['${angle['vertex']}'];
      final a = points['${angle['from']}'];
      final b = points['${angle['to']}'];
      if (v == null || a == null || b == null) continue;
      final pv = map(v), pa = map(a), pb = map(b);
      final start = math.atan2(pa.dy - pv.dy, pa.dx - pv.dx);
      var sweep = math.atan2(pb.dy - pv.dy, pb.dx - pv.dx) - start;
      while (sweep <= -math.pi) {
        sweep += 2 * math.pi;
      }
      while (sweep > math.pi) {
        sweep -= 2 * math.pi;
      }
      const r = 22.0;
      final arc = Paint()
        ..color = BrandPalette.accentOrange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;
      final right = angle['right'] == true;
      if (right) {
        final ua = (pa - pv) / (pa - pv).distance * 14;
        final ub = (pb - pv) / (pb - pv).distance * 14;
        canvas.drawPath(
          Path()
            ..moveTo(pv.dx + ua.dx, pv.dy + ua.dy)
            ..lineTo(pv.dx + ua.dx + ub.dx, pv.dy + ua.dy + ub.dy)
            ..lineTo(pv.dx + ub.dx, pv.dy + ub.dy),
          arc,
        );
      } else {
        canvas.drawArc(
          Rect.fromCircle(center: pv, radius: r),
          start,
          sweep,
          false,
          arc,
        );
      }
      final label = angle['label'];
      if (label is String) {
        final mid = start + sweep / 2;
        _label(
          canvas,
          label,
          pv + Offset(math.cos(mid), math.sin(mid)) * (r + 16),
          color: BrandPalette.accentOrange,
          size: 12,
          weight: FontWeight.w700,
        );
      }
    }
    final center = Offset(
      points.values.map((p) => p.dx).reduce((a, b) => a + b) / points.length,
      points.values.map((p) => p.dy).reduce((a, b) => a + b) / points.length,
    );
    final screenCenter = map(center);
    for (final length in lengths) {
      final a = points['${length['from']}'], b = points['${length['to']}'];
      final label = length['label'];
      if (a == null || b == null || label is! String) continue;
      final pa = map(a), pb = map(b);
      final mid = (pa + pb) / 2;
      final d = pb - pa;
      var normal = Offset(-d.dy, d.dx) / math.max(d.distance, 1e-6);
      // Outside the figure, like the point names, never across its lines.
      final out = mid - screenCenter;
      if (out.dx * normal.dx + out.dy * normal.dy < 0) normal = -normal;
      // A named point at the middle has its name there; go past it.
      final crowded = points.values.any(
        (p) => (map(p) - mid).distance < 24 && p != a && p != b,
      );
      _label(
        canvas,
        label,
        mid + normal * (crowded ? 28 : 8),
        color: colors.textSecondary,
        size: 12,
        // The label's near edge sits on that gap, whatever its width.
        align: Alignment(-normal.dx, -normal.dy),
      );
    }
    for (final entry in points.entries) {
      final p = map(entry.value);
      canvas.drawCircle(p, 3.5, Paint()..color = colors.text);
      // Put each name outside the figure, in the widest gap between the
      // lines that meet at the point, so no line runs through the letter.
      var away = map(entry.value) - screenCenter;
      away = away.distance < 1e-6 ? const Offset(1, -1) : away / away.distance;
      final spokes = [
        for (final (a, b) in lines)
          if (a == entry.key || b == entry.key)
            map(points[a == entry.key ? b : a]!) - p,
      ].where((s) => s.distance > 1e-6).map((s) => s / s.distance).toList();
      var best = away, bestScore = -double.infinity;
      for (var k = 0; k < 16; k++) {
        final angle = k * math.pi / 8;
        final dir = Offset(math.cos(angle), math.sin(angle));
        final clearance = spokes.isEmpty
            ? 1.0
            : spokes
                  .map((s) => 1 - (s.dx * dir.dx + s.dy * dir.dy))
                  .reduce(math.min);
        final outward = dir.dx * away.dx + dir.dy * away.dy;
        final score = math.min(clearance, 0.6) * 2 + outward;
        if (score > bestScore) {
          best = dir;
          bestScore = score;
        }
      }
      _label(
        canvas,
        entry.key,
        p + best * 14,
        color: colors.text,
        size: 13,
        weight: FontWeight.w700,
      );
    }
  }

  @override
  bool shouldRepaint(_GeometryPainter old) =>
      old.spec != spec || old.colors != colors;
}

/// Unit cubes at integer cells [x, y, z] (z is up), in isometric view.
/// The viewer looks from the front-right, so each cube shows its top,
/// right (+x) and front (+y) faces in three shades of the brand colour.
class _CubesPainter extends CustomPainter {
  _CubesPainter(this.spec, this.colors);
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final cells = <(int, int, int)>[
      for (final c in spec['cubes'] as List? ?? const [])
        if (c is List && c.length == 3)
          (_num(c[0]).round(), _num(c[1]).round(), _num(c[2]).round()),
    ];
    if (cells.isEmpty) return;
    final occupied = cells.toSet();
    const cos30 = 0.8660254, sin30 = 0.5;
    Offset project(num x, num y, num z) =>
        Offset((x - y) * cos30, (x + y) * sin30 - z.toDouble());
    // Fit the whole solid in the canvas.
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final (x, y, z) in cells) {
      for (final dx in [0, 1]) {
        for (final dy in [0, 1]) {
          for (final dz in [0, 1]) {
            final p = project(x + dx, y + dy, z + dz);
            minX = math.min(minX, p.dx);
            maxX = math.max(maxX, p.dx);
            minY = math.min(minY, p.dy);
            maxY = math.max(maxY, p.dy);
          }
        }
      }
    }
    const pad = 10.0;
    final scale = math.min(
      (size.width - 2 * pad) / (maxX - minX),
      math.min((size.height - 2 * pad) / (maxY - minY), 46.0),
    );
    final ox = (size.width - (maxX - minX) * scale) / 2 - minX * scale;
    final oy = (size.height - (maxY - minY) * scale) / 2 - minY * scale;
    Offset at(num x, num y, num z) {
      final p = project(x, y, z);
      return Offset(ox + p.dx * scale, oy + p.dy * scale);
    }

    final base = colors.primary;
    final top = Paint()..color = Color.lerp(base, Colors.white, 0.55)!;
    final right = Paint()..color = Color.lerp(base, Colors.white, 0.2)!;
    final front = Paint()..color = base;
    final edge = Paint()
      ..color = colors.text.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;
    void face(List<Offset> corners, Paint fill) {
      final path = Path()..addPolygon(corners, true);
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
    }

    // Back to front: farther cells (small x + y) and lower layers first.
    final ordered = cells.toList()
      ..sort((a, b) {
        final depth = (a.$1 + a.$2 + a.$3).compareTo(b.$1 + b.$2 + b.$3);
        return depth != 0 ? depth : a.$3.compareTo(b.$3);
      });
    for (final (x, y, z) in ordered) {
      if (!occupied.contains((x, y + 1, z))) {
        face([
          at(x, y + 1, z),
          at(x + 1, y + 1, z),
          at(x + 1, y + 1, z + 1),
          at(x, y + 1, z + 1),
        ], front);
      }
      if (!occupied.contains((x + 1, y, z))) {
        face([
          at(x + 1, y, z),
          at(x + 1, y + 1, z),
          at(x + 1, y + 1, z + 1),
          at(x + 1, y, z + 1),
        ], right);
      }
      if (!occupied.contains((x, y, z + 1))) {
        face([
          at(x, y, z + 1),
          at(x + 1, y, z + 1),
          at(x + 1, y + 1, z + 1),
          at(x, y + 1, z + 1),
        ], top);
      }
    }
  }

  @override
  bool shouldRepaint(_CubesPainter old) =>
      old.spec != spec || old.colors != colors;
}

class _PlaceValue extends StatelessWidget {
  const _PlaceValue({required this.spec, required this.colors});
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final columns = [
      for (final c in spec['columns'] as List? ?? const []) '$c',
    ];
    final digits = [for (final d in spec['digits'] as List? ?? const []) '$d'];
    final tints = [
      colors.primary,
      BrandPalette.turquoise,
      BrandPalette.accentOrange,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Fit all columns on a phone; scroll only beyond 9 columns.
        final width =
            ((box.maxWidth - 4.0 * columns.length) /
                    math.max(columns.length, 1))
                .clamp(40.0, 76.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < columns.length; i++)
                Container(
                  width: width,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 34,
                        child: Center(
                          child: Text(
                            columns[i],
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: TextStyle(
                              fontSize: width < 56 ? 9 : 10.5,
                              height: 1.15,
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                              tints[(columns.length - 1 - i) ~/
                                      3 %
                                      tints.length]
                                  .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                tints[(columns.length - 1 - i) ~/
                                    3 %
                                    tints.length],
                          ),
                        ),
                        child: Text(
                          i < digits.length ? digits[i] : '',
                          style: TextStyle(
                            fontSize: width < 56 ? 20 : 24,
                            fontWeight: FontWeight.w800,
                            color: colors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MathTable extends StatelessWidget {
  const _MathTable({required this.spec, required this.colors});
  final Map<String, dynamic> spec;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final header = [for (final h in spec['header'] as List? ?? const []) '$h'];
    final rows = [
      for (final r in spec['rows'] as List? ?? const [])
        if (r is List) [for (final c in r) '$c'],
    ];
    final count = [
      header.length,
      ...rows.map((r) => r.length),
    ].reduce(math.max);
    Widget cell(String text, {bool head = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: MathText(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          fontWeight: head ? FontWeight.w700 : FontWeight.w500,
          color: head ? colors.text : colors.textSecondary,
        ),
      ),
    );
    List<Widget> padded(List<String> cells, {bool head = false}) => [
      for (var i = 0; i < count; i++)
        cell(i < cells.length ? cells[i] : '', head: head),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder.all(
          color: colors.border,
          borderRadius: BorderRadius.circular(10),
        ),
        children: [
          if (header.isNotEmpty)
            TableRow(
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
              ),
              children: padded(header, head: true),
            ),
          for (final row in rows) TableRow(children: padded(row)),
        ],
      ),
    );
  }
}

/// A tiny, safe evaluator for school function expressions in `x`:
/// numbers, x, + - * / ^, parentheses, implicit multiplication (2x, 3(x+1)),
/// and sqrt/abs/sin/cos/tan. Anything else fails to parse (returns null).
class MathExpression {
  MathExpression._(this._rpn);
  final List<Object> _rpn;

  static MathExpression? tryParse(String source) {
    try {
      return MathExpression._(
        _toRpn(_tokens(source.replaceAll(' ', '').toLowerCase())),
      );
    } on FormatException {
      return null;
    }
  }

  // ln: natural logarithm, lg: base 10, as Uzbek textbooks write them.
  static const _functions = {
    'sqrt',
    'abs',
    'sin',
    'cos',
    'tan',
    'ln',
    'lg',
    'exp',
    'arcsin',
    'arccos',
    'arctan',
  };

  static List<Object> _tokens(String s) {
    final out = <Object>[];
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      if (RegExp(r'[0-9.]').hasMatch(c)) {
        final m = RegExp(r'[0-9]*\.?[0-9]+').matchAsPrefix(s, i)!;
        _implicit(out);
        out.add(double.parse(m[0]!));
        i = m.end;
      } else if (RegExp(r'[a-z]').hasMatch(c)) {
        final m = RegExp(r'[a-z]+').matchAsPrefix(s, i)!;
        final word = m[0]!;
        if (_functions.contains(word)) {
          _implicit(out);
          out.add(word);
          i = m.end;
        } else if (c == 'x') {
          _implicit(out);
          out.add('x');
          i++;
        } else if (word.startsWith('pi')) {
          _implicit(out);
          out.add(math.pi);
          i += 2;
        } else if (c == 'e') {
          _implicit(out);
          out.add(math.e);
          i++;
        } else {
          throw const FormatException('unknown name');
        }
      } else if ('+-*/^()'.contains(c)) {
        if (c == '(') _implicit(out);
        final unary =
            (c == '-' || c == '+') &&
            (out.isEmpty ||
                (out.last is String &&
                    '+-*/^('.contains(out.last as String) &&
                    out.last != ')'));
        out.add(unary ? (c == '-' ? 'neg' : 'pos') : c);
        i++;
      } else {
        throw const FormatException('bad character');
      }
    }
    return out;
  }

  static void _implicit(List<Object> out) {
    if (out.isEmpty) return;
    final last = out.last;
    if (last is double || last == 'x' || last == ')') out.add('*');
  }

  static const _precedence = {
    '+': 1,
    '-': 1,
    '*': 2,
    '/': 2,
    'neg': 3,
    'pos': 3,
    '^': 4,
  };

  static List<Object> _toRpn(List<Object> tokens) {
    final out = <Object>[], stack = <String>[];
    for (final t in tokens) {
      if (t is double || t == 'x') {
        out.add(t);
      } else if (_functions.contains(t)) {
        stack.add(t as String);
      } else if (t == '(') {
        stack.add('(');
      } else if (t == ')') {
        while (stack.isNotEmpty && stack.last != '(') {
          out.add(stack.removeLast());
        }
        if (stack.isEmpty) throw const FormatException('unbalanced');
        stack.removeLast();
        if (stack.isNotEmpty && _functions.contains(stack.last)) {
          out.add(stack.removeLast());
        }
      } else {
        final op = t as String;
        if (op == 'neg' || op == 'pos') {
          // Prefix signs bind to what follows: 2^-1 is 2^(-1).
          stack.add(op);
          continue;
        }
        final p = _precedence[op]!;
        final rightAssoc = op == '^';
        while (stack.isNotEmpty &&
            stack.last != '(' &&
            !_functions.contains(stack.last)) {
          final q = _precedence[stack.last]!;
          if (q > p || (q == p && !rightAssoc)) {
            out.add(stack.removeLast());
          } else {
            break;
          }
        }
        stack.add(op);
      }
    }
    while (stack.isNotEmpty) {
      final op = stack.removeLast();
      if (op == '(') throw const FormatException('unbalanced');
      out.add(op);
    }
    // Dry run to reject malformed input up front.
    final depth = out.fold<int>(0, (d, t) {
      if (t is double || t == 'x') return d + 1;
      if (_functions.contains(t) || t == 'neg' || t == 'pos') {
        if (d < 1) throw const FormatException('missing operand');
        return d;
      }
      if (d < 2) throw const FormatException('missing operand');
      return d - 1;
    });
    if (depth != 1) throw const FormatException('malformed');
    return out;
  }

  double evaluate(Map<String, double> vars) {
    final stack = <double>[];
    for (final t in _rpn) {
      if (t is double) {
        stack.add(t);
      } else if (t == 'x') {
        stack.add(vars['x'] ?? 0);
      } else if (t == 'neg' || t == 'pos' || _functions.contains(t)) {
        final a = stack.removeLast();
        stack.add(switch (t) {
          'neg' => -a,
          'pos' => a,
          'sqrt' => a < 0 ? double.nan : math.sqrt(a),
          'abs' => a.abs(),
          'sin' => math.sin(a),
          'cos' => math.cos(a),
          'ln' => a <= 0 ? double.nan : math.log(a),
          'lg' => a <= 0 ? double.nan : math.log(a) / math.ln10,
          'exp' => math.exp(a),
          'arcsin' => a.abs() > 1 ? double.nan : math.asin(a),
          'arccos' => a.abs() > 1 ? double.nan : math.acos(a),
          'arctan' => math.atan(a),
          _ => math.tan(a),
        });
      } else {
        final b = stack.removeLast(), a = stack.removeLast();
        stack.add(switch (t) {
          '+' => a + b,
          '-' => a - b,
          '*' => a * b,
          '/' => b == 0 ? double.nan : a / b,
          _ => math.pow(a, b).toDouble(),
        });
      }
    }
    return stack.single;
  }
}

import 'dart:convert';

import 'package:flutter/services.dart';

/// Ilmo's keyframed motion, authored in the Rive project (ilmo-rive/gen_v2.py)
/// and exported to assets/mascot/ilmo_motion.json. The app plays it with its
/// own renderer, so no Rive runtime ships in the app.
class IlmoMotion {
  IlmoMotion._(this.fps, this.rest, this.clips);

  static const asset = 'assets/mascot/ilmo_motion.json';
  static IlmoMotion? _cached;
  static Future<IlmoMotion>? _loading;

  /// The parsed motion, once [load] has completed.
  static IlmoMotion? get cached => _cached;

  static Future<IlmoMotion> load([AssetBundle? bundle]) {
    if (_cached != null) return Future.value(_cached);
    return _loading ??= (bundle ?? rootBundle).loadString(asset).then((raw) {
      final motion = IlmoMotion.parse(raw);
      _cached = motion;
      return motion;
    });
  }

  factory IlmoMotion.parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final eases = {
      for (final e in (json['eases'] as Map<String, dynamic>).entries)
        e.key: (e.value as List).map((v) => (v as num).toDouble()).toList(),
    };
    final rest = {
      for (final e in (json['rest'] as Map<String, dynamic>).entries)
        e.key: (e.value as num).toDouble(),
    };
    final clips = {
      for (final e in (json['clips'] as Map<String, dynamic>).entries)
        e.key: IlmoClip._parse(e.value as Map<String, dynamic>, eases),
    };
    return IlmoMotion._((json['fps'] as num).toDouble(), rest, clips);
  }

  final double fps;
  final Map<String, double> rest;
  final Map<String, IlmoClip> clips;
}

class IlmoClip {
  IlmoClip._(this.frames, this.loop, this._tracks);

  factory IlmoClip._parse(
    Map<String, dynamic> json,
    Map<String, List<double>> eases,
  ) {
    final tracks = <String, List<_Key>>{};
    for (final e in (json['tracks'] as Map<String, dynamic>).entries) {
      tracks[e.key] = [
        for (final k in e.value as List)
          _Key(
            (k[0] as num).toDouble(),
            (k[1] as num).toDouble(),
            switch (k[2] as String) {
              'hold' => _Ease.hold,
              'linear' => _Ease.linear,
              final name => _Ease.cubic(eases[name]!),
            },
          ),
      ];
    }
    return IlmoClip._(
      (json['duration'] as num).toDouble(),
      json['loop'] as bool,
      tracks,
    );
  }

  /// Length in frames at the motion's fps.
  final double frames;
  final bool loop;
  final Map<String, List<_Key>> _tracks;

  /// Every animated value at [frame].
  Map<String, double> sample(double frame) => {
    for (final e in _tracks.entries) e.key: _value(e.value, frame),
  };

  static double _value(List<_Key> keys, double frame) {
    if (frame <= keys.first.frame) return keys.first.value;
    for (var i = 0; i < keys.length - 1; i++) {
      final a = keys[i], b = keys[i + 1];
      if (frame < b.frame) {
        final span = b.frame - a.frame;
        if (span <= 0) return b.value;
        final t = a.ease.apply((frame - a.frame) / span);
        return a.value + (b.value - a.value) * t;
      }
    }
    return keys.last.value;
  }
}

class _Key {
  const _Key(this.frame, this.value, this.ease);
  final double frame, value;
  final _Ease ease;
}

/// The segment shape set on a keyframe, applied from that key to the next.
class _Ease {
  const _Ease._(this.kind, [this.x1 = 0, this.y1 = 0, this.x2 = 1, this.y2 = 1]);
  factory _Ease.cubic(List<double> c) => _Ease._(2, c[0], c[1], c[2], c[3]);
  static const hold = _Ease._(0);
  static const linear = _Ease._(1);

  final int kind;
  final double x1, y1, x2, y2;

  double apply(double t) => switch (kind) {
    0 => 0,
    1 => t,
    _ => _bezier(t),
  };

  /// CSS-style cubic-bezier: solve x(s) = t, return y(s).
  double _bezier(double t) {
    double bx(double s) =>
        3 * x1 * s * (1 - s) * (1 - s) + 3 * x2 * s * s * (1 - s) + s * s * s;
    double by(double s) =>
        3 * y1 * s * (1 - s) * (1 - s) + 3 * y2 * s * s * (1 - s) + s * s * s;
    double dx(double s) =>
        3 * x1 * (1 - s) * (1 - s) +
        6 * (x2 - x1) * s * (1 - s) +
        3 * (1 - x2) * s * s;
    var s = t;
    for (var i = 0; i < 6; i++) {
      final d = dx(s);
      if (d.abs() < 1e-6) break;
      s = (s - (bx(s) - t) / d).clamp(0.0, 1.0);
    }
    // Bisection fallback keeps steep curves exact.
    if ((bx(s) - t).abs() > 1e-4) {
      var lo = 0.0, hi = 1.0;
      for (var i = 0; i < 24; i++) {
        s = (lo + hi) / 2;
        if (bx(s) < t) {
          lo = s;
        } else {
          hi = s;
        }
      }
    }
    return by(s);
  }
}

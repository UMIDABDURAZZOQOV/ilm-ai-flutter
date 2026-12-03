import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/theme/app_theme.dart';
import 'package:ilm_ai_flutter/core/widgets/math_figure.dart';
import 'package:ilm_ai_flutter/core/widgets/math_text.dart';

import 'support/load_review_fonts.dart';

/// Loads flutter_math_fork's KaTeX fonts, which tests do not load by themselves.
Future<void> loadKatexFonts() async {
  final config = File('.dart_tool/package_config.json');
  final packages =
      (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
  final math = packages.cast<Map>().singleWhere(
    (p) => p['name'] == 'flutter_math_fork',
  );
  final root = Directory.fromUri(config.uri.resolve(math['rootUri'] as String));
  final fonts = Directory('${root.path}/lib/katex_fonts/fonts');
  final families = <String, List<File>>{};
  for (final file in fonts.listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    families.putIfAbsent(name.split('-').first, () => []).add(file);
  }
  for (final entry in families.entries) {
    final loader = FontLoader('packages/flutter_math_fork/${entry.key}');
    for (final file in entry.value) {
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

const figures = <Map<String, dynamic>>[
  {
    'kind': 'number_line',
    'min': 0,
    'max': 1000000,
    'step': 100000,
    'marks': [
      {'value': 300000, 'label': '300 000'},
    ],
    'caption': 'Yuz minglab sanaymiz: 10 ta yuz ming — 1 million',
  },
  {
    'kind': 'fraction_model',
    'shape': 'bar',
    'parts': 4,
    'shaded': 3,
    'caption': r'$\frac{3}{4}$ qismi bo‘yalgan',
  },
  {
    'kind': 'fraction_model',
    'shape': 'circle',
    'parts': 8,
    'shaded': 5,
    'caption': r'$\frac{5}{8}$',
  },
  {
    'kind': 'place_value',
    'columns': [
      'Yuz minglar',
      'O‘n minglar',
      'Minglar',
      'Yuzlar',
      'O‘nlar',
      'Birlar',
    ],
    'digits': [3, 2, 5, 1, 4, 6],
    'caption': '325 146 sonining xonalari',
  },
  {
    'kind': 'table',
    'header': ['Chipta', 'Narxi'],
    'rows': [
      ['Kattalar', '25 000 so‘m'],
      ['Bolalar', r'$13\,000$ so‘m'],
    ],
  },
  {
    'kind': 'bar_chart',
    'bars': [
      {'label': 'Du', 'value': 12},
      {'label': 'Se', 'value': 18},
      {'label': 'Ch', 'value': 7},
      {'label': 'Pa', 'value': 15},
    ],
    'caption': 'Haftalik kitob o‘qish (bet)',
  },
  {
    'kind': 'graph',
    'x_range': [-5, 5],
    'y_range': [-4, 6],
    'functions': [
      {'expr': '2*x + 1', 'label': r'$y = 2x + 1$'},
      {'expr': 'x^2 - 3', 'label': r'$y = x^2 - 3$'},
    ],
    'points': [
      {'x': 0, 'y': 1, 'label': 'A'},
    ],
  },
  {
    'kind': 'geometry',
    'points': {
      'A': [0, 0],
      'B': [5, 0],
      'C': [1.5, 3],
    },
    'polygons': [
      ['A', 'B', 'C'],
    ],
    'angles': [
      {'vertex': 'A', 'from': 'B', 'to': 'C', 'label': r'$63^\circ$'},
    ],
    'lengths': [
      {'from': 'A', 'to': 'B', 'label': '5 cm'},
    ],
    'caption': r'$\triangle ABC$',
  },
  {
    'kind': 'geometry',
    'points': {
      'O': [0, 0],
      'A': [2, 0],
      'B': [0, 2],
    },
    'circles': [
      {'center': 'O', 'radius': 2},
    ],
    'segments': [
      ['O', 'A'],
      ['O', 'B'],
    ],
    'angles': [
      {'vertex': 'O', 'from': 'A', 'to': 'B', 'right': true},
    ],
    'lengths': [
      {'from': 'O', 'to': 'A', 'label': 'r = 2 cm'},
    ],
    'caption': 'Aylana va radius',
  },
];

final cubeFigures = <Map<String, dynamic>>[
  {
    'kind': 'cubes',
    'cubes': [
      [0, 0, 0],
      [1, 0, 0],
      [2, 0, 0],
      [0, 1, 0],
      [0, 0, 1],
    ],
    'caption': '5 ta birlik kubdan tuzilgan jism',
  },
  {
    'kind': 'cubes',
    'cubes': [
      for (var x = 0; x < 3; x++)
        for (var y = 0; y < 2; y++)
          for (var z = 0; z < 2; z++) [x, y, z],
    ],
    'caption': r'Kuboid: $3 \times 2 \times 2 = 12$ ta kub',
  },
];

const texts = [
  r'Kasrlarni qo‘shamiz: $\frac{1}{4} + \frac{2}{4} = \frac{3}{4}$, ya’ni to‘rtdan uch.',
  r'Aralash son: $2\frac{1}{3} = \frac{7}{3}$ va $\sqrt{16} = 4$.',
  r'$$S = a \times b$$',
  r'Tenglama: $3x + 5 = 20$, demak $x = 5$. Burchak $\angle ABC = 90^\circ$.',
];

Widget host(Widget child, ThemeColors colors) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: buildAppTheme(colors),
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  ),
);

void main() {
  group('splitMath', () {
    test('separates prose, inline and display LaTeX', () {
      final parts = splitMath(r'a $x^2$ b $$y$$ c');
      expect(parts.map((p) => (p.value, p.math, p.display)).toList(), [
        ('a ', false, false),
        ('x^2', true, false),
        (' b ', false, false),
        ('y', true, true),
        (' c', false, false),
      ]);
    });

    test('keeps an unmatched or escaped dollar as text', () {
      expect(splitMath(r'narxi 5 $').single.value, r'narxi 5 $');
      expect(splitMath(r'\$5 va \$6').single.value, r'$5 va $6');
    });
  });

  test('plainMath turns short labels into readable text', () {
    expect(plainMath(r'$60^\circ$'), '60°');
    expect(plainMath(r'$\frac{3}{4}$'), '3/4');
    expect(plainMath(r'$\angle ABC \le 90^\circ$'), '∠ABC ≤ 90°');
    expect(plainMath(r'$x^2 + \sqrt{9}$'), 'x² + √9');
    // Grade 10 graph labels.
    expect(plainMath(r'$(\frac12;1)$'), '(1/2;1)');
    expect(plainMath(r'$(x_0;y_0)$'), '(x₀;y₀)');
    expect(plainMath(r'$(0{,}5;0)$'), '(0,5;0)');
    expect(plainMath(r'$2^{-1}$'), '2⁻¹');
    expect(plainMath(r'$a_{12}$'), 'a₁₂');
    expect(plainMath(r'$\operatorname{tg}\varphi$'), 'tgφ');
    expect(plainMath(r'$x \in (-\infty; 2]$'), 'x ∈ (-∞; 2]');
    expect(plainMath(r'$\log_2 x$'), 'log₂ x');
  });

  test('a backslash eaten by a JSON escape is put back', () {
    expect(MathText.repairEscapes('12=3\times4'), r'12=3\times4');
    expect(MathText.repairEscapes('\frac{1}{2}'), r'\frac{1}{2}');
    expect(MathText.repairEscapes('a\tb'), r'a\tb');
    expect(MathText.repairEscapes('3\t4'), '3\t4');
  });

  test(
    'long inline formulas break before operators and keep their spacing',
    () {
      expect(MathText.splitInline(r'720=2\times2\times5'), [
        '720',
        r'{}=2',
        r'{}\times2',
        r'{}\times5',
      ]);
      expect(MathText.splitInline('549 607 = 549 000 + 607'), [
        '549 607 ',
        '{}= 549 000 ',
        '{}+ 607',
      ]);
      // Signs that belong to a number stay with it; braces are never split.
      expect(MathText.splitInline('x = -5'), ['x ', '{}= -5']);
      expect(MathText.splitInline(r'2^{-1} \cdot (-3)'), [
        r'2^{-1} ',
        r'{}\cdot (-3)',
      ]);
      expect(MathText.splitInline(r'\frac{a+b}{2} \le 10'), [
        r'\frac{a+b}{2} ',
        r'{}\le 10',
      ]);
      expect(MathText.splitInline(r'\left( a - b'), [r'\left( a ', '{}- b']);
      expect(MathText.splitInline('12 : 3'), ['12 ', '{}: 3']);
      expect(MathText.splitInline(r'\leftarrow x'), [r'\leftarrow x']);
    },
  );

  test('plain AI formulas read like the textbook', () {
    expect(MathText.plainToTex('3/4 + 1/4'), r'\frac{3}{4} + \frac{1}{4}');
    expect(MathText.plainToTex('(8 - 3)*4'), r'(8 - 3) \cdot 4');
    // Decimals and existing LaTeX are left alone.
    expect(MathText.plainToTex('0,5/2'), '0,5/2');
    expect(MathText.plainToTex(r'\frac{1}{2}*x'), r'\frac{1}{2}*x');
  });

  group('MathExpression', () {
    double at(String e, double x) =>
        MathExpression.tryParse(e)!.evaluate({'x': x});
    test('knows the grade 10 functions: ln, lg, exp and e', () {
      expect(at('lg(x)', 1000), closeTo(3, 1e-9));
      expect(at('ln(e^x)', 2), closeTo(2, 1e-9));
      expect(at('exp(x)', 1), closeTo(2.718281828, 1e-6));
      expect(at('2^x', 3), 8);
      expect(at('ln(x)', -1).isNaN, isTrue);
      expect(at('3sin(pi*x)', 0.5), closeTo(3, 1e-9));
      expect(at('arcsin(x)', 1), closeTo(1.5707963, 1e-6));
      expect(at('arccos(x)', 0), closeTo(1.5707963, 1e-6));
      expect(at('pi/2 - arctan(x)', 0), closeTo(1.5707963, 1e-6));
      expect(at('arcsin(x)', 2).isNaN, isTrue);
    });

    test('follows school precedence and implicit multiplication', () {
      expect(at('2*x + 1', 3), 7);
      expect(at('2x+1', 3), 7);
      expect(at('-x^2', 3), -9);
      expect(at('3(x+1)', 2), 9);
      expect(at('x^2 - 3', -2), 1);
      expect(at('2^-1', 0), 0.5);
      expect(at('sqrt(x)', 16), 4);
      expect(at('abs(x-5)', 2), 3);
      expect(at('1/x', 0).isNaN, isTrue);
    });
    test('rejects anything that is not a school expression', () {
      for (final bad in ['', '2*', '(x', 'x)', 'y+1', 'exit()', 'x;1']) {
        expect(MathExpression.tryParse(bad), isNull, reason: bad);
      }
    });
  });

  for (final (name, colors) in [('light', lightColors), ('dark', darkColors)]) {
    testWidgets('every figure kind and formula renders in $name theme', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Column(
            children: [
              for (final t in texts) MathText(t),
              for (final f in [...figures, ...cubeFigures])
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: MathFigure(f),
                ),
            ],
          ),
          colors,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Math), findsWidgets);
      expect(
        find.byType(MathFigure),
        findsNWidgets(figures.length + cubeFigures.length),
      );
    });
  }

  testWidgets('text without dollars stays a plain Text', (tester) async {
    await tester.pumpWidget(
      host(const MathText('Oddiy matn 5 + 3'), lightColors),
    );
    expect(find.byType(Math), findsNothing);
    expect(find.text('Oddiy matn 5 + 3'), findsOneWidget);
  });

  testWidgets('broken LaTeX falls back to readable text instead of failing', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const MathText(r'Javob: $\frac{1}{$ son'), lightColors),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown figure kinds render nothing', (tester) async {
    await tester.pumpWidget(
      host(const MathFigure({'kind': 'hologram'}), lightColors),
    );
    expect(find.byType(CustomPaint), findsNothing);
  });

  // Review tool, not a check: MATH_GALLERY=<dir> writes light and dark PNGs.
  final out = Platform.environment['MATH_GALLERY'];
  testWidgets('write the math gallery for review', (tester) async {
    await loadReviewFonts();
    await loadKatexFonts();
    for (final (name, colors) in [
      ('light', lightColors),
      ('dark', darkColors),
    ]) {
      final key = GlobalKey();
      tester.view.physicalSize = const Size(1080, 9400);
      tester.view.devicePixelRatio = 2.7;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(colors).copyWith(
            textTheme: buildAppTheme(
              colors,
            ).textTheme.apply(fontFamily: 'Roboto'),
          ),
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (final t in texts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: MathText(
                          t,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    for (final f in [...figures, ...cubeFigures])
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: MathFigure(f),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/math_gallery_$name.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    addTearDown(tester.view.reset);
  }, skip: out == null);
}

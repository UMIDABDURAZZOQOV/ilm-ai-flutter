import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/theme/app_theme.dart';
import 'package:ilm_ai_flutter/core/widgets/math_figure.dart';
import 'package:ilm_ai_flutter/core/widgets/textbook_picture.dart';

void main() {
  const spec = {
    'kind': 'image',
    'src': 'biologiya-9/p034-hujayra-shakllari.webp',
    'width': 1085,
    'height': 821,
  };

  test('a relative picture path is served from the media host', () {
    expect(
      TextbookPicture.urlOf(spec),
      '${mediaBaseUrl}biologiya-9/p034-hujayra-shakllari.webp',
    );
    expect(
      TextbookPicture.urlOf({'src': 'https://cdn.example/a.webp'}),
      'https://cdn.example/a.webp',
    );
  });

  testWidgets('keeps the picture shape and opens it full screen on tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(darkColors),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: 360, child: MathFigure(spec)),
          ),
        ),
      ),
    );
    await tester.pump();
    final box = tester.getSize(
      find.descendant(
        of: find.byType(TextbookPicture),
        matching: find.byType(ClipRRect),
      ),
    );
    // 360 wide card minus 2 x 12 padding and a 1 px border on each side.
    expect(box.width, closeTo(334, 0.5));
    expect(box.height, closeTo(334 * 821 / 1085, 0.5));
    await tester.tap(find.byType(TextbookPicture));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('a tall picture is limited in height and keeps its shape', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(lightColors),
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: MathFigure(const {
              'kind': 'image',
              'src': 'a/tall.webp',
              'width': 400,
              'height': 1200,
            }),
          ),
        ),
      ),
    );
    await tester.pump();
    final box = tester.getSize(
      find.descendant(
        of: find.byType(TextbookPicture),
        matching: find.byType(ClipRRect),
      ),
    );
    expect(box.height, closeTo(380, 0.5));
    expect(box.width, closeTo(380 / 3, 0.5));
  });
}

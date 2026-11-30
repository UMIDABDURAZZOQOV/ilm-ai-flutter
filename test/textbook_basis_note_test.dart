import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/theme/app_theme.dart';
import 'package:ilm_ai_flutter/features/skills/presentation/skill_ui.dart';

void main() {
  for (final (language, text) in [
    ('uz', 'Maktab darsliklari asosida tuzilgan'),
    ('ru', 'Составлено по школьным учебникам'),
    ('en', 'Based on the school textbooks'),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('lesson start says it follows the textbooks $language/$dark',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(dark ? darkColors : lightColors),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(body: TextbookBasisNote(language: language)),
            ),
          ),
        );
        expect(find.text(text), findsOneWidget);
        expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

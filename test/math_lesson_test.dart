import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/core/network/api_contract.dart';
import 'package:ilm_ai_flutter/core/network/dio_client.dart';
import 'package:ilm_ai_flutter/core/providers/app_providers.dart';
import 'package:ilm_ai_flutter/core/storage/prefs_service.dart';
import 'package:ilm_ai_flutter/core/theme/app_theme.dart';
import 'package:ilm_ai_flutter/core/widgets/duo_chrome.dart';
import 'package:ilm_ai_flutter/core/widgets/math_figure.dart';
import 'package:ilm_ai_flutter/features/auth/application/auth_controller.dart';
import 'package:ilm_ai_flutter/features/learning/presentation/assessment_lesson_screen.dart';
import 'package:ilm_ai_flutter/features/mathematics/data/math_repository.dart';
import 'package:ilm_ai_flutter/features/mathematics/presentation/math_answer_editor.dart';
import 'package:ilm_ai_flutter/features/skills/data/skill_tree_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'math_widgets_test.dart' show loadKatexFonts;
import 'release_hardening_test.dart' show Adapter, reply;
import 'support/load_review_fonts.dart';

typedef Json = Map<String, dynamic>;

/// Fixtures are generated from the backend loader (services/math_curriculum),
/// so these tests use the real public lesson shape.
final lessons =
    jsonDecode(File('test/fixtures/math_lessons.json').readAsStringSync())
        as Json;

Json lesson(String key) => Map<String, dynamic>.from(lessons[key] as Map);

Json copy(Object value) =>
    jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

Dio server(Json data) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
  dio.httpClientAdapter = Adapter((request) {
    final path = request.path;
    if (path.endsWith('/catalog')) {
      final attempt = data['attempt'] as Map;
      return reply(200, {
        'assessment_version': 2,
        'subject': 'matematika',
        'grade': 5,
        'lessons': [
          {
            'key': attempt['lesson_key'],
            'sequence': 1,
            'title': attempt['title'],
            'state': 'available',
            'best_score_pct': 0,
            'source_refs': attempt['content']['source_refs'],
          },
        ],
        'source_books': [],
      });
    }
    if (path.contains('/lessons/') && path.endsWith('/start')) {
      return reply(200, data['attempt'] as Object);
    }
    if (path.endsWith('/answers')) {
      final key = (request.data as Map)['assessment_key'];
      return reply(200, (data['answers'] as Map)[key] as Object);
    }
    if (path.endsWith('/complete')) {
      return reply(200, {
        ...(data['result'] as Map),
        'stars': 3,
        'elapsed_seconds': 40,
      });
    }
    return reply(404, {'detail': 'unexpected_endpoint'});
  });
  return dio;
}

SkillTreeLesson descriptor(String key, String title) => SkillTreeLesson(
  id: -1,
  slug: key,
  assessmentKey: key,
  assessmentSubject: 'matematika',
  grade: 5,
  titleUz: title,
  titleRu: title,
  titleEn: title,
  orderIndex: 1,
  xpReward: 20,
  status: LessonStatus.unlocked,
  stars: 0,
);

final captureKey = GlobalKey();

Future<void> mount(WidgetTester tester, String key) async {
  // A phone-sized window (400 x 889 logical), like the Samsung.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.7;
  addTearDown(tester.view.reset);
  final data = lesson(key);
  SharedPreferences.setMockInitialValues({});
  final prefs = await PrefsService.create();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsServiceProvider.overrideWithValue(prefs),
        currentUserIdProvider.overrideWithValue(900777),
        dioProvider.overrideWithValue(server(data)),
      ],
      child: RepaintBoundary(
        key: captureKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(lightColors).copyWith(
            textTheme: buildAppTheme(
              lightColors,
            ).textTheme.apply(fontFamily: 'Roboto'),
          ),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: AssessmentLessonScreen(
                lesson: descriptor(
                  key,
                  (data['attempt'] as Map)['title'] as String,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapPrimary(WidgetTester tester) async {
  await tester.tap(find.byType(Duo3DButton).last);
  await tester.pumpAndSettle();
}

void main() {
  group('MathRepository', () {
    final repo = MathRepository(Dio());

    test('accepts the backend lesson payloads', () {
      for (final key in lessons.keys) {
        final data = lesson(key);
        expect(
          repo.checked(copy(data['attempt'] as Object), 'attempt'),
          isA<Map>(),
        );
        for (final answer in (data['answers'] as Map).values) {
          expect(repo.checked(copy(answer as Object), 'answer'), isA<Map>());
        }
        expect(
          repo.checked(copy(data['result'] as Object), 'result'),
          isA<Map>(),
        );
      }
    });

    test('rejects an unknown figure or answer format', () {
      final attempt = copy(lesson('math-5-p1-01-r1')['attempt'] as Object);
      (attempt['questions'] as List).first['figure'] = {'kind': 'hologram'};
      expect(
        () => repo.checked(attempt, 'attempt'),
        throwsA(isA<InvalidApiResponseException>()),
      );
      final typed = copy(lesson('math-5-p1-01-r1')['attempt'] as Object);
      final question = (typed['questions'] as List).firstWhere(
        (q) => q['response_kind'] == 'math_value',
      );
      question['answer_format'] = 'essay';
      expect(
        () => repo.checked(typed, 'attempt'),
        throwsA(isA<InvalidApiResponseException>()),
      );
    });
  });

  testWidgets('typed answers get fraction and comma keys', (tester) async {
    Json? latest;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(lightColors),
        home: Scaffold(
          body: MathAnswerEditor(
            question: const {
              'key': 'q',
              'response_kind': 'math_value',
              'answer_format': 'number',
              'unit': 'cm',
            },
            draft: const {},
            enabled: true,
            onChanged: (value) => latest = value,
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('math-value')), '3');
    await tester.tap(find.text('/'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('math-value')),
      '${latest!['value']}4',
    );
    expect(latest!['value'], '3/4');
    expect(find.text('cm'), findsOneWidget);
  });

  testWidgets('a whole Matematika lesson runs with formulas and figures', (
    tester,
  ) async {
    await mount(tester, 'math-5-p1-01-r1');
    // Theory card with its place-value figure.
    expect(find.text('Eslang: raqam va uning xonasi'), findsOneWidget);
    expect(find.byType(MathFigure), findsOneWidget);
    var guard = 0;
    while (find.byType(MathAnswerEditor).evaluate().isEmpty && guard++ < 20) {
      await tapPrimary(tester);
    }
    expect(find.byType(MathAnswerEditor), findsOneWidget);
    final attempt = lesson('math-5-p1-01-r1')['attempt'] as Map;
    for (final q in attempt['questions'] as List) {
      final answer = (lesson('math-5-p1-01-r1')['answers'] as Map)[q['key']];
      if (q['response_kind'] == 'concept_selection') {
        await tester.tap(find.text(answer['correct_answer'] as String).first);
      } else {
        await tester.enterText(find.byKey(const Key('math-value')), '1');
      }
      await tester.pump();
      await tapPrimary(tester); // Check
      final verdict = (answer['feedback'] as String)
          .split(' ')
          .take(2)
          .join(' ');
      expect(find.textContaining(verdict), findsWidgets);
      final next = find.byKey(const ValueKey('lesson_feedback_continue'));
      await tester.ensureVisible(next);
      await tester.pumpAndSettle();
      await tester.tap(next, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('20'), findsWidgets); // XP on the result screen
    expect(tester.takeException(), isNull);
  });

  testWidgets('cube solids are drawn next to their questions', (tester) async {
    await mount(tester, 'math-5-p1-30-r1');
    var guard = 0;
    while (find.byType(MathAnswerEditor).evaluate().isEmpty && guard++ < 20) {
      await tapPrimary(tester);
    }
    final figure = tester.widget<MathFigure>(find.byType(MathFigure).last);
    expect(figure.spec['kind'], 'cubes');
  });

  // Review tool: MATH_LESSON_SHOTS=<dir> writes screenshots of a math lesson.
  final out = Platform.environment['MATH_LESSON_SHOTS'];
  testWidgets('signing in to another account mid-lesson returns to the path', (
    tester,
  ) async {
    // Seen on a phone: a guest opened "AI tushuntirish", signed in to a
    // Google account that already had progress, and the lesson then reopened
    // for that account, where it was locked (403 "Bu amal hozir mavjud emas").
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.7;
    addTearDown(tester.view.reset);
    const key = 'math-5-p1-01-r1';
    final data = lesson(key);
    SharedPreferences.setMockInitialValues({});
    final prefs = await PrefsService.create();
    final account = StateProvider<int>((ref) => 900777);
    final container = ProviderContainer(
      overrides: [
        prefsServiceProvider.overrideWithValue(prefs),
        currentUserIdProvider.overrideWith((ref) => ref.watch(account)),
        dioProvider.overrideWithValue(server(data)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(lightColors),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(disableAnimations: true),
                        child: AssessmentLessonScreen(
                          lesson: descriptor(
                            key,
                            (data['attempt'] as Map)['title'] as String,
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(AssessmentLessonScreen), findsOneWidget);
    container.read(account.notifier).state = 123456; // another account
    await tester.pumpAndSettle();
    expect(find.byType(AssessmentLessonScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('write math lesson screenshots for review', (tester) async {
    await loadReviewFonts();
    await loadKatexFonts();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.7;
    addTearDown(tester.view.reset);
    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary =
            captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final key in ['math-5-p1-01-r1', 'math-5-p1-30-r1']) {
      await mount(tester, key);
      await shot('$key-theory');
      var guard = 0;
      while (find.byType(MathAnswerEditor).evaluate().isEmpty && guard++ < 20) {
        await tapPrimary(tester);
      }
      await shot('$key-question');
    }
  }, skip: out == null);
}

import 'package:flutter/material.dart';

import '../../../core/i18n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ilm_design.dart';
import '../../../core/widgets/duo_chrome.dart';
import '../../../core/widgets/mascot_image.dart';
import '../../../core/widgets/animated_ilmo.dart';
import '../../../core/widgets/math_text.dart';
import '../../../core/utils/reviewed_text.dart';
import 'skill_ui.dart';

/// Full-width explanation, a small companion in the header, and a pinned action.
/// The entire explanation remains scrollable at large text sizes.
class LessonFeedbackPanel extends StatelessWidget {
  const LessonFeedbackPanel({
    super.key,
    required this.language,
    required this.correct,
    required this.correctAnswer,
    required this.explanation,
    required this.onContinue,
    this.reviewHint = false,
    this.saving = false,
    this.saveError,
    this.source,
    this.help,
    this.answerIsSolution = false,
  });
  final String language, correctAnswer, explanation;

  /// True when [correctAnswer] is the reviewed solution sentence rather than
  /// the chosen option text, so it is not labelled "Correct answer".
  final bool answerIsSolution;
  final bool correct, reviewHint, saving;
  final VoidCallback onContinue;
  final String? saveError;
  final Widget? source;
  final Widget? help;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<AppColors>()!.colors;
    final status = correct ? c.success : c.error;
    final shortWindow = MediaQuery.sizeOf(context).height < 480;
    final visibleExplanation = correct
        ? explanation
        : explanationAfterCorrectAnswer(explanation, correctAnswer);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (saveError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              saveError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.error),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              correct ? Icons.check_circle_rounded : Icons.info_outline_rounded,
              size: 22,
              color: status,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  t(
                    correct
                        ? 'skills.lesson.correct'
                        : 'skills.lesson.incorrect',
                    language,
                  ),
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: status),
                ),
              ),
            ),
            if (MediaQuery.textScalerOf(context).scale(16) <= 24) ...[
              const SizedBox(width: 8),
              AnimatedIlmo(
                pose: correct ? MascotPose.happy : MascotPose.explaining,
                activity: correct
                    ? IlmoActivity.success
                    : IlmoActivity.encouraging,
                size: 100,
              ),
            ],
          ],
        ),
        if (!correct) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                answerIsSolution
                    ? str3(
                        language,
                        'Eslab qoling',
                        'Запомните',
                        'Keep in mind',
                      )
                    : str3(
                        language,
                        'To‘g‘ri javob',
                        'Правильный ответ',
                        'Correct answer',
                      ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              MathText(
                correctAnswer,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ],
        if (visibleExplanation.isNotEmpty) ...[
          const SizedBox(height: 8),
          MathText(
            visibleExplanation,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
        if (source != null) ...[const SizedBox(height: 8), source!],
        if (reviewHint) ...[
          const SizedBox(height: 8),
          Text(
            str3(
              language,
              'Bu savol oxirida yana chiqadi',
              'Этот вопрос появится снова в конце',
              'This question will appear again at the end',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
    // Duolingo-style verdict: the whole sheet and its action carry the result
    // colour, so the outcome is readable at a glance (icon + text keep it
    // accessible without relying on colour alone).
    final next = Duo3DButton(
      key: const ValueKey('lesson_feedback_continue'),
      color: status,
      onPressed: saving ? null : onContinue,
      child: saving
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                value: MediaQuery.disableAnimationsOf(context) ? .75 : null,
                color: c.primary,
              ),
            )
          : Text(t('skills.lesson.continue', language)),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * (shortWindow ? .7 : .42),
      ),
      child: DecoratedBox(
        key: const ValueKey('lesson_feedback_sheet'),
        decoration: BoxDecoration(
          color: Color.alphaBlend(status.withValues(alpha: .14), c.surface),
          border: Border(top: BorderSide(color: status, width: 2)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: IlmDesign.readingWidth,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Short landscape/multi-window must let both actions and
                  // the original explanation scroll into view together.
                  if (constraints.maxHeight < 180) {
                    return SingleChildScrollView(
                      key: const ValueKey('feedback_compact_scroll'),
                      primary: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          details,
                          ?help,
                          const SizedBox(height: 12),
                          next,
                        ],
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(
                        child: Scrollbar(
                          child: SingleChildScrollView(
                            primary: false,
                            child: details,
                          ),
                        ),
                      ),
                      ?help,
                      const SizedBox(height: 12),
                      next,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

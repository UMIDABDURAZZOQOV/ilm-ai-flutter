import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/product_mode.dart';
import '../../../core/network/error_message.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/widgets/google_logo.dart';
import '../../../core/widgets/animated_ilmo.dart';
import '../../../core/widgets/mascot_image.dart' show MascotPose;
import '../application/google_auth.dart';
import '../application/guest_auth.dart';

/// Signs a guest in with Google, keeping guest progress when possible.
Future<void> saveProgressWithGoogle(BuildContext context, WidgetRef ref) async {
  final language = ref.read(languageProvider);
  String tr(String uz, String ru, String en) =>
      language == 'ru' ? ru : language == 'en' ? en : uz;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final router = GoRouter.maybeOf(context);
  ref.read(guestClaimNotMergedProvider.notifier).state = false;
  try {
    final needsSetup = await signInWithGoogle(ref);
    final notMerged = ref.read(guestClaimNotMergedProvider);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          notMerged
              ? tr(
                  'Bu Google akkauntda oldingi natijalaringiz bor — o‘sha akkauntga kirdingiz.',
                  'В этом Google-аккаунте уже есть прогресс — вы вошли в него.',
                  'This Google account already has progress — you are now signed in to it.',
                )
              : tr(
                  'Natijalaringiz saqlandi!',
                  'Ваш прогресс сохранён!',
                  'Your progress is saved!',
                ),
        ),
      ),
    );
    router?.go(needsSetup ? '/setup' : (subjectsOnly ? '/learn' : '/home'));
  } catch (e) {
    if (e.toString().toLowerCase().contains('cancel')) return;
    messenger?.showSnackBar(
      SnackBar(content: Text(extractError(e, language: language))),
    );
  }
}

/// "Save your progress" card shown to guests (AI chat, settings, learn).
class SaveProgressCard extends ConsumerStatefulWidget {
  const SaveProgressCard({super.key, this.forAi = false, this.compact = false});

  /// Explains that the AI tutor needs a Google account.
  final bool forAi;
  final bool compact;

  @override
  ConsumerState<SaveProgressCard> createState() => _SaveProgressCardState();
}

class _SaveProgressCardState extends ConsumerState<SaveProgressCard> {
  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await saveProgressWithGoogle(context, ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    String tr(String uz, String ru, String en) =>
        language == 'ru' ? ru : language == 'en' ? en : uz;
    final scheme = Theme.of(context).colorScheme;
    final title = widget.forAi
        ? tr(
            'Ilmo bilan suhbat uchun Google bilan kiring',
            'Войдите через Google, чтобы общаться с Илмо',
            'Sign in with Google to chat with Ilmo',
          )
        : tr(
            'Natijangni saqlab qo‘y',
            'Сохрани свой прогресс',
            'Save your progress',
          );
    final body = widget.forAi
        ? tr(
            'Bir bosishda kirasiz — hozirgacha to‘plagan XP va darslaringiz saqlanib qoladi.',
            'Вход в одно касание — накопленные XP и уроки сохранятся.',
            'One tap — the XP and lessons you have so far stay with you.',
          )
        : tr(
            'Telefon almashsa yoki ilova o‘chsa ham XP va darslaringiz yo‘qolmasin.',
            'Чтобы XP и уроки не пропали при смене телефона или удалении приложения.',
            'Keep your XP and lessons even if you change phones or reinstall.',
          );
    return Card(
      key: const ValueKey('save_progress_card'),
      elevation: 0,
      color: scheme.primaryContainer.withValues(alpha: .55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.compact) ...[
              const Center(
                child: AnimatedIlmo(pose: MascotPose.happy, size: 96),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              title,
              textAlign: widget.compact ? TextAlign.start : TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: widget.compact ? TextAlign.start : TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const ValueKey('save_progress_google'),
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    )
                  : const GoogleLogo(size: 20),
              label: Text(tr('Google bilan kirish', 'Войти через Google', 'Continue with Google')),
            ),
          ],
        ),
      ),
    );
  }
}

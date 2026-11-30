import '../../../core/widgets/motion.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/product_mode.dart';
import '../../../core/config/phone_qa.dart';
import '../../phone_qa/phone_qa_pairing.dart';
import '../../../core/config/integrated_beta.dart';
import 'beta_login.dart';
import 'ilm_access_login.dart';
import 'qa_age_check.dart';
import '../../../core/i18n/app_localizations.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/api_contract.dart';
import '../../../core/network/error_message.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_banner.dart';
import '../../../core/widgets/ilmo_brand_mark.dart';
import '../../../core/widgets/premium_button.dart';
import '../../../core/widgets/google_logo.dart';
import '../application/google_auth.dart';
import '../application/guest_auth.dart';

/// One Google entry for new and returning learners. The backend verifies the
/// Google identity before issuing an app session; an email address alone never
/// authenticates a learner. Legacy server contracts remain for older clients.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _googleLoading = false;
  bool _checkingGoogleAge = false;
  bool _ilmKeyBusy = false;
  String? _error;

  bool get _googleBusy => _googleLoading || _checkingGoogleAge;

  @override
  void initState() {
    super.initState();
    // Pre-warm the backend (Render free plan spins down after idle) so the
    // Google token exchange isn't the request that pays the ~30-60s wake-up
    // cost — fire it now, while the user is still picking their account.
    ref.read(dioProvider).get('/health').then((_) {}, onError: (_) {});
  }

  String _getAuthErrorMessage(Object err, String language) {
    String tr(String uz, String ru, String en) => language == 'ru'
        ? ru
        : language == 'en'
        ? en
        : uz;

    if (err is GoogleAuthException) {
      return extractError(err, language: language);
    }
    // A network timeout or gateway response does not prove a cold server wake.
    final isTimeout =
        err is TimeoutException ||
        (err is DioException &&
            (err.type == DioExceptionType.connectionTimeout ||
                err.type == DioExceptionType.receiveTimeout ||
                err.type == DioExceptionType.sendTimeout)) ||
        (err is DioException &&
            err.response?.statusCode != null &&
            [502, 503, 504].contains(err.response!.statusCode)) ||
        err.toString().toLowerCase().contains('timeout');

    if (isTimeout) {
      return tr(
        "Tarmoq yoki server vaqtida javob bermadi. Ulanishni tekshirib, qayta urinib ko'ring.",
        'Сеть или сервер не ответили вовремя. Проверьте соединение и повторите попытку.',
        'The network or server did not respond in time. Check your connection and retry.',
      );
    }

    if (err is DioException && err.type == DioExceptionType.connectionError) {
      return tr(
        "Internet aloqasi yo'q. Tarmoq ulanishini tekshiring.",
        'Нет подключения к интернету. Проверьте соединение.',
        'No internet connection. Please check your network.',
      );
    }

    if (err is DioException &&
        err.response?.statusCode != null &&
        err.response!.statusCode! >= 500) {
      return tr(
        "Serverda xatolik yuz berdi (${err.response!.statusCode}). Birozdan so'ng qayta urinib ko'ring.",
        'Ошибка сервера (${err.response!.statusCode}). Пожалуйста, повторите попытку позже.',
        'Server error (${err.response!.statusCode}). Please try again in a moment.',
      );
    }

    final extracted = extractError(err, language: ref.read(languageProvider));
    if (extracted.isNotEmpty &&
        extracted != 'An unexpected error occurred. Please try again.' &&
        extracted != 'Request failed. Please try again.') {
      return extracted;
    }

    return tr(
      "Kirishda xatolik yuz berdi. Qayta urinib ko'ring.",
      'Произошла ошибка при входе. Попробуйте еще раз.',
      'An error occurred during sign-in. Please try again.',
    );
  }

  Future<void> _handleGoogle() async {
    if (_googleBusy || _ilmKeyBusy) return;
    if (ilmAccessQaEnabled(apiBaseUrl)) {
      setState(() => _checkingGoogleAge = true);
      final language = ref.read(languageProvider);
      final allowed = await confirmQaAdultEntry(context, language);
      if (!mounted) return;
      setState(() => _checkingGoogleAge = false);
      if (!allowed) return;
    }
    setState(() {
      _googleLoading = true;
      _error = null;
    });
    try {
      final needsOnboarding = await signInWithGoogle(ref);
      if (mounted) {
        if (needsOnboarding) {
          context.go('/setup');
        } else {
          context.go(subjectsOnly ? '/learn' : '/home');
        }
      }
    } catch (e) {
      // Backing out of the Google sheet throws CANCELED — a user choice, not an error.
      final canceled = e.toString().toLowerCase().contains('cancel');
      if (mounted && !canceled) {
        final language = ref.read(languageProvider);
        setState(() => _error = _getAuthErrorMessage(e, language));
      }
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  bool _guestLoading = false;
  bool _guestHidden = false;

  Future<void> _handleGuest() async {
    if (_googleBusy || _guestLoading) return;
    setState(() {
      _guestLoading = true;
      _error = null;
    });
    try {
      final needsSetup = await startAsGuest(ref);
      if (mounted) {
        context.go(needsSetup ? '/setup' : (subjectsOnly ? '/learn' : '/home'));
      }
    } on GuestModeUnavailable {
      // Server has guest mode off: keep Google as the only way in.
      if (mounted) setState(() => _guestHidden = true);
    } catch (e) {
      if (mounted) {
        final language = ref.read(languageProvider);
        setState(() => _error = _getAuthErrorMessage(e, language));
      }
    } finally {
      if (mounted) setState(() => _guestLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ilmKeyQa = ilmAccessQaEnabled(apiBaseUrl);
    final colors = Theme.of(context).extension<AppColors>()!.colors;
    final language = ref.watch(languageProvider);
    String tr(String uz, String ru, String en) => language == 'ru'
        ? ru
        : language == 'en'
        ? en
        : uz;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 64).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: IlmoBrandMark()),
                      if (phoneQaEnabled) const PhoneQaPairing(),
                      const SizedBox(height: 16),
                      Text(
                        'ILM AI',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colors.primary,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        header: true,
                        child: Text(
                          integratedBeta
                              ? tr(
                                  'ILM AI bilan o‘rganing',
                                  'Учитесь с ILM AI',
                                  'Learn with ILM AI',
                                )
                              : t('auth.login.title', language),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: colors.text,
                            letterSpacing: -0.5,
                            height: 1.2,
                          ),
                        ),
                      ),
                      if (!integratedBeta || ilmKeyQa) ...[
                        const SizedBox(height: 12),
                        Text(
                          ilmKeyQa
                              ? tr(
                                  'Kirish usulini tanlang.',
                                  'Выберите способ входа.',
                                  'Choose how to sign in.',
                                )
                              : tr(
                                  "Google bilan bir marta bosib kiring — ro‘yxatdan o‘tish ham, kirish ham shu.",
                                  'Войдите одним нажатием через Google — это и регистрация, и вход.',
                                  'Continue with Google in one tap — it both signs you up and logs you in.',
                                ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 32),
                        Semantics(
                          liveRegion: true,
                          child: ErrorBanner(
                            message: _error,
                            onDismiss: () => setState(() => _error = null),
                          ),
                        ),
                        PremiumButton(
                          key: const ValueKey('login_google'),
                          onPressed: _googleBusy || _ilmKeyBusy
                              ? null
                              : _handleGoogle,
                          outline: true,
                          borderRadius: 20,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_googleLoading)
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    value:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? .75
                                        : null,
                                    semanticsLabel: tr(
                                      'Kirilmoqda',
                                      'Выполняется вход',
                                      'Signing in',
                                    ),
                                    strokeWidth: 2.5,
                                    color: colors.primary,
                                  ),
                                )
                              else
                                const GoogleLogo(size: 22),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  ilmKeyQa
                                      ? tr(
                                          'Google orqali davom etish',
                                          'Продолжить через Google',
                                          'Continue with Google',
                                        )
                                      : tr(
                                          'RO‘YXATDAN O‘TISH',
                                          'ЗАРЕГИСТРИРОВАТЬСЯ',
                                          'SIGN UP',
                                        ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!integratedBeta && !ilmKeyQa && !_guestHidden) ...[
                          const SizedBox(height: 14),
                          TextButton(
                            key: const ValueKey('login_guest'),
                            onPressed: _googleBusy || _guestLoading
                                ? null
                                : _handleGuest,
                            style: TextButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              foregroundColor: colors.textSecondary,
                            ),
                            child: _guestLoading
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: colors.primary,
                                    ),
                                  )
                                : Text(
                                    tr(
                                      'Kirmasdan boshlash',
                                      'Начать без входа',
                                      'Start without signing in',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ],
                      ],
                      if (integratedBeta && !ilmKeyQa) const BetaLogin(),
                      if (ilmKeyQa)
                        IlmAccessLogin(
                          blocked: _googleBusy,
                          onBusyChanged: (busy) =>
                              setState(() => _ilmKeyBusy = busy),
                        ),
                    ],
                  ).motion(context).fadeIn(duration: 220.ms, curve: Curves.easeOut),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../data/auth_models.dart';
import 'auth_controller.dart';

/// Duolingo-style start: learn first, sign in with Google later.
///
/// The phone keeps a random device key (never shown, never sent anywhere but
/// `/auth/guest`). The server stores only its digest. A guest session's
/// refresh token is credential-bound (`ilmref_…`), which is how the app tells
/// a guest from a Google account without storing anything extra.
const guestKeyStorageName = 'ilm_guest_key';
final _guestKeyFormat = RegExp(r'^ilm1_[A-Za-z0-9_-]{43}$');

bool isGuestRefreshToken(String? token) =>
    token != null && token.startsWith('ilmref_');

final isGuestSessionProvider = Provider<bool>((ref) {
  final tokens = ref.watch(authControllerProvider).valueOrNull;
  return isGuestRefreshToken(tokens?.refreshToken);
});

/// Set after a Google sign-in when the Google account already had its own
/// progress, so the guest's progress was not merged into it.
final guestClaimNotMergedProvider = StateProvider<bool>((ref) => false);

class GuestModeUnavailable implements Exception {
  const GuestModeUnavailable();
}

String newGuestKey([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => source.nextInt(256));
  return 'ilm1_${base64UrlEncode(bytes).replaceAll('=', '')}';
}

Future<String> _storedKey(WidgetRef ref, {bool fresh = false}) async {
  final storage = ref.read(secureStorageProvider);
  final existing = fresh ? null : await storage.read(key: guestKeyStorageName);
  if (existing != null && _guestKeyFormat.hasMatch(existing)) return existing;
  final key = newGuestKey();
  await storage.write(key: guestKeyStorageName, value: key);
  return key;
}

Future<Map<String, dynamic>> _guestSession(WidgetRef ref, String key) async {
  final response = await ref
      .read(dioProvider)
      .post<Map<String, dynamic>>(
        '/auth/guest',
        data: {'key': key},
        options: Options(extra: {'skipAuth': true}),
      );
  final payload = response.data;
  if (payload == null || payload['needs_onboarding'] is! bool) {
    throw const FormatException('Invalid guest response');
  }
  return payload;
}

/// Starts (or resumes) the guest account on this phone.
/// Returns true when the profile (name + age) still needs to be filled in.
Future<bool> startAsGuest(WidgetRef ref) async {
  Map<String, dynamic> payload;
  try {
    payload = await _guestSession(ref, await _storedKey(ref));
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    if (status == 404) throw const GuestModeUnavailable();
    // The stored key was already turned into a Google account: start fresh.
    if (status != 401) rethrow;
    payload = await _guestSession(ref, await _storedKey(ref, fresh: true));
  }
  final needsOnboarding = payload['needs_onboarding'] as bool;
  await ref
      .read(authControllerProvider.notifier)
      .login(AuthResponse.fromJson(payload), needsOnboarding: needsOnboarding);
  return ref.read(needsProfileSetupProvider) == true;
}

/// After Google sign-in: move the guest's progress onto a fresh Google
/// account. Returns the session to keep (the claimed one, or [google]).
Future<Map<String, dynamic>> claimGuestProgress(
  WidgetRef ref, {
  required String guestRefreshToken,
  required Map<String, dynamic> google,
}) async {
  try {
    final response = await ref
        .read(dioProvider)
        .post<Map<String, dynamic>>(
          '/auth/guest/claim',
          data: {'guest_refresh_token': guestRefreshToken},
          options: Options(
            extra: {'skipAuth': true},
            headers: {'Authorization': 'Bearer ${google['access_token']}'},
          ),
        );
    final claimed = response.data;
    if (claimed != null && claimed['claimed'] == true) {
      await ref.read(secureStorageProvider).delete(key: guestKeyStorageName);
      return claimed;
    }
    if (claimed != null && claimed['claimed'] == false) {
      ref.read(guestClaimNotMergedProvider.notifier).state = true;
    }
  } catch (_) {
    // Signing in must still work if the claim fails; the guest row stays.
  }
  return google;
}

/// The post-lesson "save your progress" sheet is offered once per app session.
final guestSavePromptShownProvider = StateProvider<bool>((ref) => false);

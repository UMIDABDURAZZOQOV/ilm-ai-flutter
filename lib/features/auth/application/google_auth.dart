import 'dart:convert';
import 'dart:async';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import '../../../core/network/api_contract.dart';
import '../../../core/network/dio_client.dart';
import '../data/auth_models.dart';
import 'guest_auth.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';
import '../../../core/config/integrated_beta.dart';
export 'auth_controller.dart' show needsProfileSetupProvider;

const googleAuthTimeout = Duration(
  seconds: 30,
); // Network phase; browser allows time for 2FA.

Future<String> waitForGoogleCallback(
  Future<String> browser, {
  Duration timeout = const Duration(minutes: 5),
}) => browser.timeout(
  timeout,
  onTimeout: () =>
      throw const GoogleAuthException(GoogleAuthFailure.interactionExpired),
);

String createCodeVerifier() => base64UrlEncode(
  List<int>.generate(48, (_) => Random.secure().nextInt(256)),
).replaceAll('=', '');
String codeChallenge(String verifier) => base64UrlEncode(
  sha256.convert(utf8.encode(verifier)).bytes,
).replaceAll('=', '');

/// States issued earlier in this app session, newest last. Used only to tell
/// a stale callback (an older attempt delivered late) from an unknown one.
final _earlierStates = <String>[];

String? _callbackProblem(Uri? uri, String state) {
  if (uri == null) return 'parse';
  if (uri.scheme != mobileAppScheme) return 'scheme:${uri.scheme}';
  if (uri.host != 'auth') return 'host:${uri.host}';
  if (uri.path != '/callback') return 'path:${uri.path}';
  if (uri.userInfo.isNotEmpty) return 'userinfo';
  if (uri.hasFragment) return 'fragment';
  if (uri.queryParameters.containsKey('access_token') ||
      uri.queryParameters.containsKey('refresh_token')) {
    return 'tokens';
  }
  final states = uri.queryParametersAll['state'] ?? const <String>[];
  if (states.isEmpty) return 'state-missing';
  if (states.length != 1) return 'state-repeated';
  if (states.single != state) {
    return _earlierStates.contains(states.single) ? 'state-old' : 'state-unknown';
  }
  return null;
}

String validatedGoogleCode(String callback, String state) {
  final uri = Uri.tryParse(callback);
  final problem = _callbackProblem(uri, state);
  if (problem != null) {
    throw GoogleAuthException(GoogleAuthFailure.invalidCallback, problem);
  }
  uri!;
  final error = uri.queryParameters['error'];
  if (error != null) {
    throw GoogleAuthException(
      error == 'cancelled'
          ? GoogleAuthFailure.cancelled
          : GoogleAuthFailure.providerFailed,
    );
  }
  if (uri.queryParametersAll['code']?.length != 1 ||
      (uri.queryParameters['code'] ?? '').isEmpty) {
    throw const GoogleAuthException(
      GoogleAuthFailure.invalidCallback,
      'code-missing',
    );
  }
  return uri.queryParameters['code']!;
}

Future<bool> signInWithGoogle(WidgetRef ref) async {
  final repo = ref.read(authRepositoryProvider);
  final verifier = createCodeVerifier();
  final url = await repo
      .prepareGoogleLogin(codeChallenge(verifier))
      .timeout(googleAuthTimeout);
  _earlierStates.add(url.state);
  if (_earlierStates.length > 5) _earlierStates.removeAt(0);
  final result = await waitForGoogleCallback(
    FlutterWebAuth2.authenticate(
      url: url.authUrl,
      callbackUrlScheme: mobileAppScheme,
    ),
  );
  final code = validatedGoogleCode(result, url.state);
  if (!ref.context.mounted) return false;
  final current = await ref.read(secureTokenStorageProvider).getTokens();
  var data = await repo
      .exchangeMobileCode(code, verifier)
      .timeout(googleAuthTimeout);
  if (isGuestRefreshToken(current?.refreshToken)) {
    data = await claimGuestProgress(
      ref,
      guestRefreshToken: current!.refreshToken,
      google: data,
    ).timeout(googleAuthTimeout, onTimeout: () => data);
  }
  if (!ref.context.mounted) {
    await repo
        .logout(data['refresh_token'] as String)
        .catchError((Object _) {});
    return false;
  }
  await ref
      .read(authControllerProvider.notifier)
      .login(
        AuthResponse.fromJson(data),
        needsOnboarding: data['needs_onboarding'] == true,
      );
  return ref.read(needsProfileSetupProvider) == true;
}

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilm_ai_flutter/features/auth/application/guest_auth.dart';

void main() {
  test('guest key matches the server format and is random', () {
    final key = newGuestKey();
    expect(RegExp(r'^ilm1_[A-Za-z0-9_-]{43}$').hasMatch(key), isTrue);
    expect(newGuestKey(), isNot(key));
    expect(newGuestKey(Random(1)), newGuestKey(Random(1)));
  });

  test('guest sessions are recognised only by their bound refresh token', () {
    expect(isGuestRefreshToken('ilmref_abc_def'), isTrue);
    expect(isGuestRefreshToken('ref_abc'), isFalse);
    expect(isGuestRefreshToken(''), isFalse);
    expect(isGuestRefreshToken(null), isFalse);
  });
}

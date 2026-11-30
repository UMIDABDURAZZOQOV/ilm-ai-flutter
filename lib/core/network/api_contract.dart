/// A capability mismatch is distinct from an expired session or bad credentials.
class ApiCompatibilityException implements Exception {
  const ApiCompatibilityException();
}

class InvalidApiResponseException implements Exception {
  const InvalidApiResponseException();
}

enum GoogleAuthFailure {
  cancelled,
  interactionExpired,
  invalidCallback,
  providerFailed,
  notConfigured,
}

class GoogleAuthException implements Exception {
  final GoogleAuthFailure failure;

  /// Short, secret-free label of the check that failed (never a code/state).
  final String? reason;
  const GoogleAuthException(this.failure, [this.reason]);
}

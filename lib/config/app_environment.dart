/// Compile-time configuration supplied with Flutter's `--dart-define` option.
abstract final class AppEnvironment {
  /// Source branch supplied by the build workflow or a local `--dart-define`.
  static const String buildBranch = String.fromEnvironment(
    'HACKI_BUILD_BRANCH',
    defaultValue: 'unknown',
  );

  /// The commit selected for a PR build or a manual branch build.
  static const String buildSha = String.fromEnvironment('HACKI_BUILD_SHA');

  /// Public HTTPS base URL of the optional Hacker News fallback backend.
  static const String backendUrl = String.fromEnvironment('HACKI_BACKEND_URL');

  /// Shared backend API key. Empty values leave fallback disabled.
  static const String backendApiKey = String.fromEnvironment(
    'HACKI_BACKEND_API_KEY',
  );
}

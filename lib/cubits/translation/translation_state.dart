part of 'translation_cubit.dart';

class TranslationState extends Equatable {
  const TranslationState({
    this.available = false,
    this.enabled = false,
    this.targetLanguage,
    this.translations =
        const <(int, String), ({String source, String translation})>{},
    this.pending = const <(int, String), String>{},
    this.failures = const <(int, String), String>{},
    this.error,
  });

  final bool available;
  final bool enabled;
  final String? targetLanguage;
  // Keep results and failure suppression for the screen's loaded comments.
  // The shared service owns the bounded hot cache across screens.
  final Map<(int, String), ({String source, String translation})> translations;
  final Map<(int, String), String> pending;
  final Map<(int, String), String> failures;
  final String? error;

  bool get configured => targetLanguage != null;
  int get pendingCount => pending.length;
  String? translationFor({required int commentId, required String source}) {
    if (!enabled || targetLanguage == null) return null;
    final ({String source, String translation})? translated =
        translations[(commentId, targetLanguage!)];
    if (translated == null || translated.source != source) return null;
    return translated.translation;
  }

  bool hasFailed({required int commentId, required String source}) =>
      enabled &&
      targetLanguage != null &&
      failures[(commentId, targetLanguage!)] == source;

  TranslationState copyWith({
    bool? available,
    bool? enabled,
    Map<(int, String), ({String source, String translation})>? translations,
    Map<(int, String), String>? pending,
    Map<(int, String), String>? failures,
    String? error,
    bool clearError = false,
  }) => TranslationState(
    available: available ?? this.available,
    enabled: enabled ?? this.enabled,
    targetLanguage: targetLanguage,
    translations: translations ?? this.translations,
    pending: pending ?? this.pending,
    failures: failures ?? this.failures,
    error: clearError ? null : error ?? this.error,
  );

  @override
  List<Object?> get props => <Object?>[
    available,
    enabled,
    targetLanguage,
    translations,
    pending,
    failures,
    error,
  ];
}

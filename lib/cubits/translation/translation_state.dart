part of 'translation_cubit.dart';

class TranslationState extends Equatable {
  const TranslationState({
    this.available = false,
    this.enabled = false,
    this.targetLanguage,
    this.translations = const <String, String>{},
    this.pending = const <String>{},
    this.failures = const <String>{},
    this.error,
  });

  final bool available;
  final bool enabled;
  final String? targetLanguage;
  final Map<String, String> translations;
  final Set<String> pending;
  final Set<String> failures;
  final String? error;

  bool get configured => targetLanguage != null;
  int get pendingCount => pending.length;
  String? translationFor(String source) =>
      enabled ? translations[source] : null;

  TranslationState copyWith({
    bool? available,
    bool? enabled,
    Map<String, String>? translations,
    Set<String>? pending,
    Set<String>? failures,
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

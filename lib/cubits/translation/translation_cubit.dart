import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/services/native_translation_service.dart';

part 'translation_state.dart';

class TranslationCubit extends Cubit<TranslationState> {
  TranslationCubit({TranslationService? service})
    : _service = service ?? NativeTranslationService.instance,
      super(const TranslationState());

  final TranslationService _service;
  int _generation = 0;

  Future<void> initialize({String? targetLanguage}) async {
    setTargetLanguage(targetLanguage);
    final bool available = await _service.isAvailable();
    if (isClosed) return;
    emit(state.copyWith(available: available));
  }

  /// Settings configure the target; null/empty means translation is off.
  void setTargetLanguage(String? target) {
    final String? language = target == null || target.isEmpty ? null : target;
    if (language == state.targetLanguage) return;
    _generation++;
    emit(
      TranslationState(
        available: state.available,
        targetLanguage: language,
        enabled: language != null,
      ),
    );
  }

  void toggle({String? targetLanguage}) {
    if (targetLanguage != null && targetLanguage != state.targetLanguage) {
      setTargetLanguage(targetLanguage);
      return;
    }
    if (state.targetLanguage == null || !state.available) return;
    _generation++;
    emit(
      state.copyWith(
        enabled: !state.enabled,
        pending: const <String>{},
        failures: const <String>{},
        clearError: true,
      ),
    );
  }

  Future<void> translate(String source) async {
    if (isClosed ||
        !state.enabled ||
        !state.available ||
        state.targetLanguage == null ||
        source.trim().isEmpty ||
        state.translations.containsKey(source) ||
        state.pending.contains(source) ||
        state.failures.contains(source)) {
      return;
    }
    final int generation = _generation;
    final String target = state.targetLanguage!;
    emit(state.copyWith(pending: <String>{...state.pending, source}));
    try {
      final String translated = await _service.translate(
        text: source,
        targetLanguage: target,
      );
      if (isClosed || generation != _generation || !state.enabled) return;
      final Map<String, String> translations = <String, String>{
        ...state.translations,
        source: translated,
      };
      if (translations.length > 256) {
        translations.remove(translations.keys.first);
      }
      emit(
        state.copyWith(
          translations: translations,
          pending: <String>{...state.pending}..remove(source),
        ),
      );
    } on Object {
      if (isClosed || generation != _generation || !state.enabled) return;
      final Set<String> failures = <String>{...state.failures, source};
      if (failures.length > 256) failures.remove(failures.first);
      emit(
        state.copyWith(
          pending: <String>{...state.pending}..remove(source),
          failures: failures,
          error: 'Translation unavailable. Showing original text.',
        ),
      );
    }
  }

  void retry() {
    if (isClosed) return;
    emit(state.copyWith(failures: const <String>{}, clearError: true));
  }

  void clearError() {
    if (!isClosed) emit(state.copyWith(clearError: true));
  }

  @override
  Future<void> close() {
    _generation++;
    return super.close();
  }
}

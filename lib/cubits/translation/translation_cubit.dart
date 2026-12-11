import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/services/services.dart';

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
    if (isClosed) return;
    final String? language = target == null || target.isEmpty ? null : target;
    if (language == state.targetLanguage) return;
    _generation++;
    emit(
      TranslationState(
        available: state.available,
        targetLanguage: language,
        enabled: language != null,
        translations: state.translations,
      ),
    );
  }

  void toggle({String? targetLanguage}) {
    if (isClosed) return;
    if (targetLanguage != null && targetLanguage != state.targetLanguage) {
      setTargetLanguage(targetLanguage);
      return;
    }
    if (state.targetLanguage == null || !state.available) return;
    _generation++;
    emit(
      state.copyWith(
        enabled: !state.enabled,
        pending: const <(int, String), String>{},
        failures: const <(int, String), String>{},
        clearError: true,
      ),
    );
  }

  Future<void> translate({
    required int commentId,
    required String source,
  }) async {
    if (isClosed ||
        !state.enabled ||
        !state.available ||
        state.targetLanguage == null ||
        source.trim().isEmpty) {
      return;
    }
    final int generation = _generation;
    final String target = state.targetLanguage!;
    final (int, String) key = (commentId, target);
    if (state.translations[key]?.source == source ||
        state.pending[key] == source ||
        state.failures[key] == source) {
      return;
    }
    emit(
      state.copyWith(
        translations: <(int, String), ({String source, String translation})>{
          ...state.translations,
        }..remove(key),
        pending: <(int, String), String>{...state.pending, key: source},
        failures: <(int, String), String>{...state.failures}..remove(key),
      ),
    );
    try {
      final String translated = await _service.translate(
        commentId: commentId,
        text: source,
        targetLanguage: target,
      );
      if (isClosed ||
          generation != _generation ||
          !state.enabled ||
          state.pending[key] != source) {
        return;
      }
      final Map<(int, String), ({String source, String translation})>
      translations = <(int, String), ({String source, String translation})>{
        ...state.translations,
        key: (source: source, translation: translated),
      };
      if (translations.length > 256) {
        translations.remove(translations.keys.first);
      }
      emit(
        state.copyWith(
          translations: translations,
          pending: <(int, String), String>{...state.pending}..remove(key),
        ),
      );
    } on Object {
      if (isClosed ||
          generation != _generation ||
          !state.enabled ||
          state.pending[key] != source) {
        return;
      }
      final Map<(int, String), String> failures = <(int, String), String>{
        ...state.failures,
        key: source,
      };
      if (failures.length > 256) failures.remove(failures.keys.first);
      emit(
        state.copyWith(
          pending: <(int, String), String>{...state.pending}..remove(key),
          failures: failures,
          error: 'Translation unavailable. Showing original text.',
        ),
      );
    }
  }

  void retry() {
    if (isClosed) return;
    emit(
      state.copyWith(
        failures: const <(int, String), String>{},
        clearError: true,
      ),
    );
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

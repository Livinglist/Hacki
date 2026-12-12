import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart';
import 'package:hacki/services/services.dart';

part 'translation_state.dart';

class TranslationCubit extends Cubit<TranslationState> {
  TranslationCubit({TranslationService? service})
    : _service = service ?? NativeTranslationService.instance,
      super(const TranslationState());

  final TranslationService _service;
  int _generation = 0;
  bool _suspended = false;
  bool _entryInitiallyEnabled = true;

  Future<void> initialize({
    String? targetLanguage,
    bool initiallyEnabled = true,
  }) async {
    if (isClosed) return;
    _entryInitiallyEnabled = initiallyEnabled;
    _resetPreparationFailures();
    _setTargetLanguage(
      targetLanguage,
      enabled: initiallyEnabled,
      resetFailures: false,
    );
    final bool available = await _service.isAvailable();
    if (isClosed) return;
    emit(state.copyWith(available: available));
  }

  /// Settings change the target while retaining this thread's display choice.
  void setTargetLanguage(String? target) => _setTargetLanguage(target);

  void _setTargetLanguage(
    String? target, {
    bool? enabled,
    bool resetFailures = true,
  }) {
    if (isClosed) return;
    final String? language = target == null || target.isEmpty ? null : target;
    final bool shouldEnable =
        language != null &&
        (enabled ??
            (state.configured ? state.enabled : _entryInitiallyEnabled));
    if (language == state.targetLanguage && shouldEnable == state.enabled) {
      return;
    }
    if (resetFailures && language != state.targetLanguage) {
      _resetPreparationFailures();
    }
    _generation++;
    emit(
      TranslationState(
        available: state.available,
        targetLanguage: language,
        enabled: shouldEnable,
        translations: state.translations,
      ),
    );
  }

  void toggle({String? targetLanguage}) {
    if (isClosed) return;
    if (targetLanguage != null && targetLanguage != state.targetLanguage) {
      // A new target supplied to this action explicitly requests its display.
      _setTargetLanguage(targetLanguage, enabled: true);
      return;
    }
    if (state.targetLanguage == null || !state.available) return;
    if (!state.enabled) _resetPreparationFailures();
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

  /// Background work can finish late; its result must not affect a new session.
  void suspend() {
    if (isClosed || _suspended) return;
    _suspended = true;
    _generation++;
    emit(
      state.copyWith(
        pending: const <(int, String), String>{},
        clearError: true,
      ),
    );
  }

  /// The comments owner requeues loaded comments after restoring the app.
  void resume() {
    if (isClosed || !_suspended) return;
    _suspended = false;
    retry();
  }

  Future<void> translate({
    required int commentId,
    required String source,
  }) async {
    if (isClosed ||
        _suspended ||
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
      emit(
        state.copyWith(
          translations: translations,
          pending: <(int, String), String>{...state.pending}..remove(key),
        ),
      );
    } on Object catch (error) {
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
      final bool interrupted =
          error is PlatformException &&
          <String>{
            'cancelled',
            'translation_cancelled',
          }.contains(error.code.toLowerCase());
      emit(
        state.copyWith(
          pending: <(int, String), String>{...state.pending}..remove(key),
          failures: failures,
          error: interrupted
              ? null
              : 'Translation unavailable. Showing original text.',
        ),
      );
    }
  }

  void retry() {
    if (isClosed) return;
    _resetPreparationFailures();
    emit(
      state.copyWith(
        failures: const <(int, String), String>{},
        clearError: true,
      ),
    );
  }

  void _resetPreparationFailures() {
    if (_service case final RetryableTranslationService retryable) {
      retryable.resetFailures();
    }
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

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:logger/logger.dart';

abstract interface class TranslationService {
  Future<bool> isAvailable();

  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  });
}

/// Optional recovery for engines that remember failed language preparation.
abstract interface class RetryableTranslationService {
  void resetFailures();
}

/// On-device translation with bounded caching and request deduplication.
class NativeTranslationService
    implements TranslationService, RetryableTranslationService {
  NativeTranslationService({
    MethodChannel channel = const MethodChannel('hacki/translation'),
    TranslationCacheRepository? cacheRepository,
    this.cacheCapacity = 256,
    this.maxConcurrentRequests = 2,
  }) : assert(cacheCapacity > 0, 'cacheCapacity must be positive'),
       assert(maxConcurrentRequests > 0, 'concurrency must be positive'),
       _channel = channel,
       _cacheRepository = cacheRepository ?? TranslationCacheRepository();

  /// Whether this build includes the native translation channel.
  ///
  /// Only the Play flavor bundles ML Kit on Android. The default Runner
  /// scheme on iOS uses Apple's translation framework.
  static bool get isIncluded =>
      defaultTargetPlatform != TargetPlatform.android || appFlavor == 'play';

  static final NativeTranslationService instance = NativeTranslationService();

  final int cacheCapacity;
  final int maxConcurrentRequests;
  final MethodChannel _channel;
  final TranslationCacheRepository _cacheRepository;
  final LinkedHashMap<(int, String), TranslationCacheEntry> _cache =
      LinkedHashMap<(int, String), TranslationCacheEntry>();
  final Map<(int, String, String), _TranslationRequest> _inFlight =
      <(int, String, String), _TranslationRequest>{};
  final Map<(int, String), _TranslationRequest> _latestRequests =
      <(int, String), _TranslationRequest>{};
  final Queue<Future<void> Function()> _queue =
      Queue<Future<void> Function()>();
  int _activeRequests = 0;
  int _cacheGeneration = 0;
  Future<void> _storageBarrier = Future<void>.value();
  Future<void> _failureResetBarrier = Future<void>.value();
  final Set<String> _loggedFailures = <String>{};

  @override
  void resetFailures() {
    _loggedFailures.clear();
    _failureResetBarrier = _failureResetBarrier.then(
      (_) => _resetNativeFailures(),
    );
  }

  Future<void> _resetNativeFailures() async {
    try {
      await _channel.invokeMethod<void>('resetFailures');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  /// On iOS, check an English language pair without preparing a model.
  @override
  Future<bool> isAvailable({String? targetLanguage}) async {
    try {
      if (targetLanguage == null) {
        return await _channel.invokeMethod<bool>('isAvailable') ?? false;
      }
      return await _channel.invokeMethod<bool>(
            'isLanguageSupported',
            <String, String>{'targetLanguage': targetLanguage},
          ) ??
          false;
    } on MissingPluginException catch (error) {
      _logFailure(error, stage: 'availability', target: targetLanguage);
      return false;
    } on PlatformException catch (error) {
      _logFailure(error, stage: 'availability', target: targetLanguage);
      return false;
    }
  }

  // Only record diagnostic identifiers. Platform messages, arbitrary details
  // and stack traces can include the text being translated.
  static final RegExp _identifier = RegExp(r'^[a-zA-Z0-9_>.-]{1,160}$');

  void _logFailure(Object error, {required String stage, String? target}) {
    final PlatformException? platform = error is PlatformException
        ? error
        : null;
    final String code = platform?.code ?? error.runtimeType.toString();
    if (const <String>{
      'cancelled',
      'translation_cancelled',
    }.contains(code.toLowerCase())) {
      return;
    }
    final Object? details = platform?.details;
    final Map<Object?, Object?> fields = details is Map<Object?, Object?>
        ? details
        : const <Object?, Object?>{};
    final String message = <String>[
      '[Translation] platform=${defaultTargetPlatform.name}',
      'source=en',
      if (target != null && _identifier.hasMatch(target)) 'target=$target',
      if (fields['stage'] case final String value
          when _identifier.hasMatch(value))
        'stage=$value'
      else
        'stage=$stage',
      if (_identifier.hasMatch(code)) 'code=$code',
      for (final String name in const <String>['exception', 'reason'])
        if (fields[name] case final String value
            when _identifier.hasMatch(value))
          '$name=$value',
      for (final String name in const <String>['mlKitCode', 'downloadCode'])
        if (fields[name] case final int value) '$name=$value',
    ].join(' ');
    // A failed model can affect hundreds of comments in the same thread.
    if (_loggedFailures.length < 16 && _loggedFailures.add(message)) {
      locator.maybeGet<Logger>()?.e(message);
    }
  }

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) {
    final String target = TranslationCacheRepository.normalizeLanguage(
      targetLanguage,
    );
    if (text.trim().isEmpty || target == 'en') {
      return Future<String>.value(text);
    }
    final (int, String) key = (commentId, target);
    final (int, String, String) requestKey = (commentId, target, text);
    final _TranslationRequest? pending = _inFlight[requestKey];
    final TranslationCacheEntry? cached = _cache.remove(key);
    if (cached != null && cached.sourceText == text) {
      // The native result can be hot while its persistent write is pending.
      // Preserve that version's write token when another caller reuses it.
      if (pending != null) {
        _latestRequests[key] = pending;
      } else {
        // Returning a saved version invalidates another edit's pending result.
        _latestRequests.remove(key);
      }
      _cache[key] = cached;
      return Future<String>.value(cached.translatedText);
    }
    if (pending != null) {
      _latestRequests[key] = pending;
      return pending.completer.future;
    }

    final _TranslationRequest request = _TranslationRequest();
    final int generation = _cacheGeneration;
    _inFlight[requestKey] = request;
    _latestRequests[key] = request;
    bool isCurrent() =>
        generation == _cacheGeneration &&
        identical(_latestRequests[key], request);
    _queue.add(() async {
      try {
        await _storageBarrier;
        final TranslationCacheEntry? saved = await _loadSaved(
          commentId,
          target,
        );
        if (saved != null && saved.sourceText == text) {
          if (isCurrent()) _remember(key, saved);
          request.completer.complete(saved.translatedText);
          return;
        }
        final String translated = await _translatePreservingStructure(
          text,
          target,
        );
        if (isCurrent()) {
          final TranslationCacheEntry entry = TranslationCacheEntry(
            sourceText: text,
            translatedText: translated,
          );
          _remember(key, entry);
          await _persist(commentId, target, entry, isCurrent);
        }
        request.completer.complete(translated);
      } on Object catch (error, stackTrace) {
        request.completer.completeError(error, stackTrace);
        _logFailure(error, stage: 'translateBatch', target: target);
      } finally {
        // Clear cache and edited-source requests can replace this record while
        // native work is running. Never remove a newer request's bookkeeping.
        if (identical(_inFlight[requestKey], request)) {
          _inFlight.remove(requestKey);
        }
        if (identical(_latestRequests[key], request)) {
          _latestRequests.remove(key);
        }
      }
    });
    _drainQueue();
    return request.completer.future;
  }

  void _remember((int, String) key, TranslationCacheEntry entry) {
    // Avoid retaining exceptionally large comments in the hot memory cache.
    if (entry.sourceText.length + entry.translatedText.length > 32768) return;
    _cache
      ..remove(key)
      ..[key] = entry;
    while (_cache.length > cacheCapacity) {
      _cache.remove(_cache.keys.first);
    }
  }

  Future<TranslationCacheEntry?> _loadSaved(int id, String target) async {
    try {
      return await _cacheRepository.load(commentId: id, targetLanguage: target);
    } on Object {
      return null;
    }
  }

  Future<void> _persist(
    int id,
    String target,
    TranslationCacheEntry entry,
    bool Function() isCurrent,
  ) async {
    try {
      await _cacheRepository.save(
        commentId: id,
        targetLanguage: target,
        entry: entry,
        shouldWrite: isCurrent,
      );
    } on Object {
      // Storage is an optimization: a successful native result stays readable.
      return;
    }
  }

  Future<void> clearCache() {
    _cacheGeneration++;
    _cache.clear();
    _latestRequests.clear();
    _inFlight.clear();
    return _storageBarrier = _storageBarrier.then((_) => _clearSaved());
  }

  Future<void> _clearSaved() async {
    try {
      await _cacheRepository.clear();
    } on Object {
      return;
    }
  }

  void _drainQueue() {
    while (_activeRequests < maxConcurrentRequests && _queue.isNotEmpty) {
      final Future<void> Function() operation = _queue.removeFirst();
      _activeRequests++;
      unawaited(
        operation().whenComplete(() {
          _activeRequests--;
          _drainQueue();
        }),
      );
    }
  }

  // HN text has already been normalized into paragraphs, *emphasis*, URLs,
  // and retained code blocks. Never send protected content to the translator.
  static const String _emailAtom = r"""[A-Z0-9.!#$%&'*+/=?^_`{|}~-]""";
  static const String _emailAtomWithoutBacktick =
      r"""[A-Z0-9.!#$%&'*+/=?^_{|}~-]""";
  static const String _emailDomain = r'[A-Z0-9.-]+\.[A-Z]{2,}';
  static final RegExp _protected = RegExp(
    r'<pre><code>[\s\S]*?</code></pre>|'
    // A backtick span is code unless the complete span and suffix form an
    // email local-part. Excluding backticks in the first repetition keeps this
    // guard from repeatedly backtracking over possible closing delimiters.
    '(?!`$_emailAtomWithoutBacktick*`$_emailAtom*@$_emailDomain)'
    r'`[^`]*`|https?://[^\s<>]+|mailto:[^\s<>]+|'
    '(?:$_emailAtom+|'
    r'"(?:[^"\\\r\n]|\\[^\r\n])*")@'
    '$_emailDomain|'
    r'www\.[^\s<>]+|\n+|\*',
    caseSensitive: false,
  );

  static final RegExp _lettersOrNumbers = RegExp(
    r'[\p{L}\p{N}]',
    unicode: true,
  );
  static const int _maxChunkLength = 3000;
  static const int _maxBatchTexts = 32;
  static const int _maxBatchLength = 16000;

  Future<String> _translatePreservingStructure(
    String text,
    String target,
  ) async {
    final List<_TranslationPart> parts = <_TranslationPart>[];
    int offset = 0;
    for (final RegExpMatch match in _protected.allMatches(text)) {
      _planProse(text.substring(offset, match.start), parts);
      parts.add(_TranslationPart(match.group(0)!));
      offset = match.end;
    }
    _planProse(text.substring(offset), parts);

    final List<String> texts = <String>[
      for (final _TranslationPart part in parts)
        if (part.translate) part.text,
    ];
    final List<String> translations = <String>[];
    int start = 0;
    while (start < texts.length) {
      int end = start;
      int length = 0;
      while (end < texts.length &&
          end - start < _maxBatchTexts &&
          length + texts[end].length <= _maxBatchLength) {
        length += texts[end].length;
        end++;
      }
      final List<String> batch = texts.sublist(start, end);
      await _failureResetBarrier;
      final Object? response = await _channel.invokeMethod<Object?>(
        'translateBatch',
        <String, Object>{'texts': batch, 'targetLanguage': target},
      );
      if (response is! List<Object?> ||
          response.length != batch.length ||
          response.any(
            (Object? value) => value is! String || value.trim().isEmpty,
          )) {
        throw PlatformException(
          code: 'translation_failed',
          message: 'The native translator returned an invalid batch.',
          details: const <String, String>{'stage': 'response'},
        );
      }
      translations.addAll(
        response.cast<String>().map((String text) => text.trim()),
      );
      start = end;
    }

    final StringBuffer output = StringBuffer();
    int translatedIndex = 0;
    for (final _TranslationPart part in parts) {
      output.write(
        part.translate ? translations[translatedIndex++] : part.text,
      );
    }
    return output.toString();
  }

  void _planProse(String prose, List<_TranslationPart> parts) {
    if (prose.trim().isEmpty) {
      parts.add(_TranslationPart(prose));
      return;
    }
    final int start = prose.length - prose.trimLeft().length;
    final int end = prose.trimRight().length;
    parts.add(_TranslationPart(prose.substring(0, start)));
    String remaining = prose.substring(start, end);
    while (remaining.isNotEmpty) {
      int length = remaining.length;
      if (length > _maxChunkLength) {
        length = remaining.lastIndexOf(' ', _maxChunkLength);
        if (length <= 0) length = _maxChunkLength;
        // Keep UTF-16 surrogate pairs within one native input.
        final int last = remaining.codeUnitAt(length - 1);
        if (last >= 0xD800 && last <= 0xDBFF) length--;
      }
      final String chunk = remaining.substring(0, length);
      final String source = chunk.trimRight();
      parts
        ..add(
          _TranslationPart(
            source,
            translate: _lettersOrNumbers.hasMatch(source),
          ),
        )
        ..add(_TranslationPart(chunk.substring(source.length)));
      remaining = remaining.substring(length);
      final int whitespace = remaining.length - remaining.trimLeft().length;
      parts.add(_TranslationPart(remaining.substring(0, whitespace)));
      remaining = remaining.substring(whitespace);
    }
    parts.add(_TranslationPart(prose.substring(end)));
  }
}

class _TranslationRequest {
  final Completer<String> completer = Completer<String>();
}

class _TranslationPart {
  const _TranslationPart(this.text, {this.translate = false});

  final String text;
  final bool translate;
}

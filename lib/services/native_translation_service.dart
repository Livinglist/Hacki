import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:hacki/repositories/repositories.dart';

abstract interface class TranslationService {
  Future<bool> isAvailable();

  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  });
}

/// On-device translation with bounded caching and request deduplication.
class NativeTranslationService implements TranslationService {
  NativeTranslationService({
    MethodChannel channel = const MethodChannel('hacki/translation'),
    TranslationCacheRepository? cacheRepository,
    this.cacheCapacity = 256,
    this.maxConcurrentRequests = 2,
  }) : assert(cacheCapacity > 0, 'cacheCapacity must be positive'),
       assert(maxConcurrentRequests > 0, 'concurrency must be positive'),
       _channel = channel,
       _cacheRepository = cacheRepository ?? TranslationCacheRepository();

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

  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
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

  Future<String> _translatePreservingStructure(
    String text,
    String target,
  ) async {
    final StringBuffer output = StringBuffer();
    int offset = 0;
    for (final RegExpMatch match in _protected.allMatches(text)) {
      output
        ..write(
          await _translateProse(text.substring(offset, match.start), target),
        )
        ..write(match.group(0));
      offset = match.end;
    }
    output.write(await _translateProse(text.substring(offset), target));
    return output.toString();
  }

  Future<String> _translateProse(String prose, String target) async {
    if (prose.trim().isEmpty) return prose;
    final int start = prose.length - prose.trimLeft().length;
    final int end = prose.trimRight().length;
    final StringBuffer output = StringBuffer(prose.substring(0, start));
    String remaining = prose.substring(start, end);
    // Keep each native request small and split long prose at word boundaries.
    while (remaining.isNotEmpty) {
      int length = remaining.length;
      if (length > 3000) {
        length = remaining.lastIndexOf(' ', 3000);
        if (length <= 0) length = 3000;
        // Do not split a UTF-16 surrogate pair.
        final int last = remaining.codeUnitAt(length - 1);
        if (last >= 0xD800 && last <= 0xDBFF) length--;
      }
      final String source = remaining.substring(0, length);
      final String? translated = await _channel.invokeMethod<String>(
        'translate',
        <String, String>{'text': source, 'targetLanguage': target},
      );
      if (translated == null || translated.trim().isEmpty) {
        throw PlatformException(
          code: 'translation_failed',
          message: 'The native translator returned no text.',
        );
      }
      output.write(translated);
      remaining = remaining.substring(length);
      final int whitespace = remaining.length - remaining.trimLeft().length;
      output.write(remaining.substring(0, whitespace));
      remaining = remaining.substring(whitespace);
    }
    output.write(prose.substring(end));
    return output.toString();
  }
}

class _TranslationRequest {
  final Completer<String> completer = Completer<String>();
}

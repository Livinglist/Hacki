import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';

abstract interface class TranslationService {
  Future<bool> isAvailable();

  Future<String> translate({
    required String text,
    required String targetLanguage,
  });
}

/// On-device translation with bounded caching and request deduplication.
class NativeTranslationService implements TranslationService {
  NativeTranslationService({
    MethodChannel channel = const MethodChannel('hacki/translation'),
    this.cacheCapacity = 256,
    this.maxConcurrentRequests = 2,
  }) : assert(cacheCapacity > 0, 'cacheCapacity must be positive'),
       assert(maxConcurrentRequests > 0, 'concurrency must be positive'),
       _channel = channel;

  static final NativeTranslationService instance = NativeTranslationService();

  final int cacheCapacity;
  final int maxConcurrentRequests;
  final MethodChannel _channel;
  final LinkedHashMap<(String, String), String> _cache =
      LinkedHashMap<(String, String), String>();
  final Map<(String, String), Future<String>> _inFlight =
      <(String, String), Future<String>>{};
  final Queue<Future<void> Function()> _queue =
      Queue<Future<void> Function()>();
  int _activeRequests = 0;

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
    required String text,
    required String targetLanguage,
  }) {
    final String target = targetLanguage.replaceAll('_', '-');
    if (text.trim().isEmpty || target == 'en') {
      return Future<String>.value(text);
    }
    final (String, String) key = (text, target);
    final String? cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return Future<String>.value(cached);
    }
    final Future<String>? pending = _inFlight[key];
    if (pending != null) return pending;

    final Completer<String> completer = Completer<String>();
    _inFlight[key] = completer.future;
    _queue.add(() async {
      try {
        final String translated = await _translatePreservingStructure(
          text,
          target,
        );
        // Avoid retaining exceptionally large comments in the memory cache.
        if (text.length + translated.length <= 32768) {
          _cache[key] = translated;
          while (_cache.length > cacheCapacity) {
            _cache.remove(_cache.keys.first);
          }
        }
        completer.complete(translated);
      } on Object catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      } finally {
        unawaited(_inFlight.remove(key));
      }
    });
    _drainQueue();
    return completer.future;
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
  static final RegExp _protected = RegExp(
    r'<pre><code>[\s\S]*?</code></pre>|`[^`]*`|https?://[^\s<>]+|'
    r'mailto:[^\s<>]+|[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}|'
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

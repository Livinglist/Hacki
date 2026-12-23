import 'package:flutter/services.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';

/// Keeps the visible story ready for ActivityKit before iOS suspends Flutter.
class ThreadActivityService with Loggable {
  static const MethodChannel _channel = MethodChannel('hacki/thread_activity');
  static ThreadActivityService? _visible;

  @override
  String get logIdentifier => 'ThreadActivityService';

  Future<void> show({
    required Story story,
    required List<Comment> comments,
    required List<String> blocked,
    required Set<String> keywords,
    required NetworkProxy proxy,
  }) {
    _visible = this;
    Comment? latest;
    for (final Comment comment in comments) {
      if ((latest != null && latest.time >= comment.time) ||
          comment.dead ||
          comment.deleted ||
          comment.hidden ||
          comment.isPending ||
          comment.isHiddenByUser ||
          comment.text.trim().isEmpty ||
          blocked.contains(comment.by) ||
          (keywords.isNotEmpty &&
              keywords.any(comment.text.toLowerCase().contains))) {
        continue;
      }
      latest = comment;
    }

    return _setThread(<String, Object>{
      'id': story.id,
      'title': story.title,
      if (latest != null) ...<String, Object>{
        'author': latest.by,
        'preview': latest.text,
      },
      'options': <String, Object>{
        'blocked': blocked,
        'keywords': keywords.toList(),
        if (proxy.isActive) ...<String, Object>{
          'proxyHost': proxy.host,
          'proxyPort': proxy.port!,
        },
      },
    });
  }

  Future<void> clear() async {
    // The next route can register before Flutter disposes the previous one.
    if (_visible != this) return;
    _visible = null;
    await _setThread(null);
  }

  Future<void> _setThread(Map<String, Object>? arguments) async {
    try {
      await _channel.invokeMethod<void>('setThread', arguments);
    } on PlatformException catch (error) {
      logWarning('Could not prepare Live Activity: ${error.code}.');
    } on MissingPluginException {
      logWarning('Live Activities are unavailable.');
    }
  }
}

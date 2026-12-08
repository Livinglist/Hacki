import 'package:hacki/config/constants.dart';

export 'package:hacki/l10n/l10n.dart' show StringI18n;

extension StringExtension on String {
  int? get itemId {
    final RegExp regex = RegExp(RegExpConstants.number);
    final RegExp exception = RegExp(RegExpConstants.linkSuffix);
    final String match = regex.stringMatch(replaceAll(exception, '')) ?? '';
    return int.tryParse(match);
  }

  bool get isStoryLink => contains('news.ycombinator.com/item');

  String removeAllEmojis() {
    final RegExp regex = RegExp(
      r'(\u00a9|\u00ae|[\u2000-\u3300]|\ud83c[\ud000-\udfff]|\ud83d[\ud000-\udfff]|\ud83e[\ud000-\udfff])',
    );
    return replaceAllMapped(regex, (_) => '');
  }
}

extension CommentTextStringExtension on String {
  static const List<String> _invalidTexts = <String>[
    '[delayed]',
    '[deleted]',
    '[flagged]',
    '[dead]',
  ];

  bool get isValidCommentText => !_invalidTexts.contains(trim());
}

extension OptionalStringExtension on String? {
  bool get isNullOrEmpty {
    if (this == null) return true;
    return this!.trim().isEmpty;
  }

  bool get isNotNullOrEmpty => !isNullOrEmpty;
}

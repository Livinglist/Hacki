import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/extensions/date_time_extension.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() {
  setUpAll(initializeDateFormatting);

  setUp(() {
    L10n.languageCode = 'en';
    DateDisplayFormat.clearCache();
  });

  tearDown(() {
    L10n.languageCode = '';
    DateDisplayFormat.clearCache();
  });

  test('relative dates handle singular and plural units', () {
    final DateTime now = DateTime.now();
    expect(
      now.subtract(const Duration(minutes: 1)).toTimeAgoString(),
      '1 minute ago',
    );
    expect(
      now.subtract(const Duration(minutes: 2)).toTimeAgoString(),
      '2 minutes ago',
    );
    expect(now.toTimeAgoString(), 'just now');
  });

  test('zero counts use plural forms in story metadata', () {
    final Story story = Story.empty();
    expect(story.simpleMetadata, contains('0 points 0 comments'));
    expect(story.screenReaderLabel, contains('0 points and 0 comments'));
  });

  test('zero does not become one in French, Portuguese or Hindi', () {
    for (final String language in <String>['fr', 'pt', 'hi']) {
      L10n.languageCode = language;
      final String metadata =
          '{score, plural, one{1 point} other{{score} '
                  'points}} {comments, plural, one{1 comment} '
                  'other{{comments} comments}} {time}'
              .i18nWith(<String, Object>{
                'score': 0,
                'comments': 0,
                'time': '',
              });
      expect('0'.allMatches(metadata).length, 2, reason: language);
    }
  });

  test('date cache distinguishes locale and date format', () {
    final DateTime date = DateTime(2025, 5, 16, 13, 45);
    final int timestamp = date.millisecondsSinceEpoch;
    final String english = DateDisplayFormat.yMMMd.convertToString(timestamp);
    expect(english, DateFormat.yMMMd('en').add_Hm().format(date));
    expect(
      DateDisplayFormat.yMd.convertToString(timestamp),
      DateFormat.yMd('en').add_Hm().format(date),
    );

    L10n.languageCode = 'fr';
    final String french = DateDisplayFormat.yMMMd.convertToString(timestamp);
    expect(french, DateFormat.yMMMd('fr').add_Hm().format(date));
    expect(french, isNot(english));
  });

  test('Traditional Chinese dates use the supported regional Intl locale', () {
    final DateTime date = DateTime(2025, 5, 16, 13, 45);
    L10n.languageCode = 'zh_TW';
    expect(L10n.current.localeName, 'zh_TW');
    expect(
      DateDisplayFormat.yMMMEd.convertToString(date.millisecondsSinceEpoch),
      DateFormat.yMMMEd('zh_TW').add_Hm().format(date),
    );
  });

  test('feed descriptions keep the Ask HN and Show HN names', () {
    for (final String language in L10n.languageNames.keys) {
      L10n.languageCode = language;
      expect(StoryType.ask.description, contains('Ask HN'), reason: language);
      expect(StoryType.show.description, contains('Show HN'), reason: language);
      expect(
        StoryType.askNew.description,
        contains('Ask HN'),
        reason: language,
      );
      expect(
        StoryType.showNew.description,
        contains('Show HN'),
        reason: language,
      );
    }
  });

  test('existing enum and preference objects use the current language', () {
    const ItemMenuAction action = ItemMenuAction.reply;
    const SkipButtonsPreference preference = SkipButtonsPreference();
    final String englishAction = action.description;
    final String englishPreference = preference.title;

    L10n.languageCode = 'fr';
    expect(action.description, 'Reply'.i18n);
    expect(preference.title, 'Skip Buttons'.i18n);
    expect(action.description, isNot(englishAction));
    expect(preference.title, isNot(englishPreference));
    expect(action.name, 'reply');
    expect(preference.key, 'skipButtonsPreference');
  });
}

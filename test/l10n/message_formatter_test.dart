import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/l10n/message_formatter.dart';

void main() {
  test('formats named values without interpreting their contents', () {
    expect(
      MessageFormatter.format('{name}: {count}', <String, Object>{
        'name': r'{count} costs $5',
        'count': 3,
      }, locale: 'en'),
      r'{count} costs $5: 3',
    );
  });

  test('preserves apostrophes, punctuation, whitespace and line breaks', () {
    expect(
      MessageFormatter.format(
        "  It's {name}'s choice.\nKeep it!  ",
        <String, Object>{'name': 'Sam'},
        locale: 'en',
      ),
      "  It's Sam's choice.\nKeep it!  ",
    );
  });

  test('exact numeric selectors take precedence over plural categories', () {
    const String template =
        '{n, plural, =0{no items} =1{exactly one} '
        'one{category one} other{{n} items}}';
    expect(_format(template, 0), 'no items');
    expect(_format(template, 1), 'exactly one');
    expect(_format(template, 2), '2 items');
    expect(_format(template, 1.0), 'exactly one');
  });

  test('category names do not act as exact numeric selectors', () {
    const String template =
        '{n, plural, zero{zero} one{one} two{two} other{other}}';
    expect(_format(template, 0), 'other');
    expect(_format(template, 1), 'one');
    expect(_format(template, 2), 'other');
    expect(_format(template, 0, locale: 'fr'), 'one');
  });

  test('zero follows French, Portuguese and Hindi plural rules', () {
    const String template = '{n, plural, one{{n} unit} other{{n} units}}';
    for (final String locale in <String>['fr', 'pt', 'hi']) {
      expect(_format(template, 0, locale: locale), '0 unit', reason: locale);
    }
  });

  test('supports every Arabic cardinal plural category', () {
    const String template =
        '{n, plural, zero{zero} one{one} two{two} '
        'few{few} many{many} other{other}}';
    const Map<int, String> cases = <int, String>{
      0: 'zero',
      1: 'one',
      2: 'two',
      3: 'few',
      11: 'many',
      100: 'other',
    };
    for (final MapEntry<int, String> entry in cases.entries) {
      expect(_format(template, entry.key, locale: 'ar'), entry.value);
    }
  });

  test('falls back to other when the selected category has no option', () {
    const String template = '{n, plural, one{one} other{other}}';
    expect(_format(template, 2, locale: 'ar'), 'other');
  });

  test('renders nested plural arguments and scopes hash substitutions', () {
    const String template =
        '{n, plural, other{# folders: '
        '{files, plural, one{# file} other{# files}}; # folders}}';
    expect(
      MessageFormatter.format(template, <String, Object>{
        'n': 3,
        'files': 2,
      }, locale: 'en'),
      '3 folders: 2 files; 3 folders',
    );
    expect(_format('{n, plural, other{# items}}', 1234), '1,234 items');
    expect(
      MessageFormatter.format('# {name}', <String, Object>{
        'name': 'tag',
      }, locale: 'en'),
      '# tag',
    );
  });

  test('validates and returns all required named arguments', () {
    expect(
      MessageFormatter.validate(
        '{author}: {n, plural, one{{item}} other{{n} {items}}}',
      ),
      <String>{'author', 'n', 'item', 'items'},
    );
    expect(
      () => MessageFormatter.validate('{name}').add('other'),
      throwsUnsupportedError,
    );
  });

  test('missing values and nonnumeric plural counts fail clearly', () {
    expect(
      () => MessageFormatter.format('{name}', <String, Object>{}, locale: 'en'),
      throwsArgumentError,
    );
    expect(
      () => MessageFormatter.format(
        '{n, plural, other{items}}',
        <String, Object>{'n': 'three'},
        locale: 'en',
      ),
      throwsArgumentError,
    );
    for (final num value in <num>[double.nan, double.infinity]) {
      expect(
        () => _format('{n, plural, other{items}}', value),
        throwsArgumentError,
      );
    }
  });

  test('rejects malformed and unsupported message formats', () {
    for (final String template in <String>[
      '{name',
      'name}',
      '{}',
      '{n, plural, one{x}}',
      '{n, plural, one{x} one{y} other{z}}',
      '{n, plural, =1{x} =1.0{y} other{z}}',
      '{n, plural, =bad{x} other{z}}',
      '{n, plural, one{x} other{z}',
      '{n, select, other{x}}',
      '{n, number}',
      '{n, plural, offset:1 one{x} other{z}}',
      '{n, plural, bogus{x} other{z}}',
    ]) {
      expect(
        () => MessageFormatter.validate(template),
        throwsFormatException,
        reason: template,
      );
    }
  });

  test('cached parsing still applies the current locale on each render', () {
    const String template = '{n, plural, one{one} other{other}}';
    expect(_format(template, 0), 'other');
    expect(_format(template, 0, locale: 'fr'), 'one');
    expect(_format(template, 0), 'other');
  });

  test('an unknown English template falls back using English plural rules', () {
    const I18nMessages french = I18nMessages('fr');
    const String source =
        '{n, plural, one{1 fallback example} other{{n} fallback examples}}';
    expect(
      french.format(source, <String, Object>{'n': 0}),
      '0 fallback examples',
    );
    expect(french.translate('A literal {brace} key'), 'A literal {brace} key');
  });
}

String _format(String template, num count, {String locale = 'en'}) =>
    MessageFormatter.format(template, <String, Object>{
      'n': count,
    }, locale: locale);

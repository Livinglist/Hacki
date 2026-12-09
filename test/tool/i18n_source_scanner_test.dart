import 'package:flutter_test/flutter_test.dart';

import '../../tool/i18n/source_scanner.dart';

void main() {
  test('extracts exact literals from getter and formatted messages', () {
    expect(
      extractI18nStrings('''
void build() {
  'Language'.i18n;
  'Cancel'.i18n;
  'Cancel'.i18n;
  'Replying to {author}'.i18nWith({'author': username});
}
'''),
      <String>{'Language', 'Cancel', 'Replying to {author}'},
    );
  });

  test(
    'preserves adjacent literals, escapes, whitespace and multiline values',
    () {
      expect(
        extractI18nStrings(r'''
void build() {
  ' Go To ' 'Root'.i18n;
  'I agree to '.i18n;
  'We\'re ready\nNext line'.i18n;
  r'Cost $5\path'.i18n;
  """First line
Second line""".i18n;
  ('Parenthesized').i18n;
}
'''),
        <String>{
          ' Go To Root',
          'I agree to ',
          "We're ready\nNext line",
          r'Cost $5\path',
          'First line\nSecond line',
          'Parenthesized',
        },
      );
    },
  );

  test(
    'ignores comments, quoted examples, declarations and unrelated calls',
    () {
      expect(
        extractI18nStrings('''
// 'Comment'.i18n
/* 'Block comment'.i18nWith({}) */
const example = "'Quoted example'.i18n";
extension Translation on String {
  String get i18n => this;
  String i18nWith(Map<String, Object> arguments) => this;
}
void build() {
  i18nWith('Unqualified function argument');
  'Other method'.trim();
}
'''),
        isEmpty,
      );
    },
  );

  test(
    'resolves forward top-level const aliases and literal concatenation',
    () {
      expect(
        extractI18nStrings('''
const label = prefix + ' settings';
const prefix = 'Language';
void build() { label.i18n; }
'''),
        <String>{'Language settings'},
      );
    },
  );

  test('uses the declaration scope of an outer alias', () {
    expect(
      extractI18nStrings('''
const base = 'Outer';
const alias = base;
void build() {
  const base = 'Inner';
  alias.i18n;
  base.i18n;
  {
    const base = 'Nested';
    base.i18n;
  }
  base.i18n;
}
'''),
      <String>{'Outer', 'Inner', 'Nested'},
    );
  });

  test(
    'resolves same-file const class fields and unqualified member aliases',
    () {
      expect(
        extractI18nStrings('''
class Labels {
  static const title = 'Language';
  static const alias = title;
  void build() { alias.i18n; }
}
void build() { Labels.title.i18n; }
'''),
        <String>{'Language'},
      );
    },
  );

  test('rejects nonconstant values and shadowed outer constants', () {
    for (final String body in <String>[
      "final label = 'Mutable'; label.i18n;",
      "var label = 'Mutable'; label.i18n;",
      "String label = 'Mutable'; label.i18n;",
      'for (final label in labels) { label.i18n; }',
      'try {} catch (label) { label.i18n; }',
      'if (value case final String label) { label.i18n; }',
      'final (label,) = value; label.i18n;',
      'switch (value) { case final String label: label.i18n; }',
    ]) {
      expect(
        () => extractI18nStrings("const label = 'Outer'; void f() { $body }"),
        throwsFormatException,
        reason: body,
      );
    }
    expect(
      () => extractI18nStrings(
        "const label = 'Outer'; "
        'void f(String label) { label.i18n; }',
      ),
      throwsFormatException,
    );
    expect(
      () => extractI18nStrings(
        "const label = 'Outer'; "
        'void f() { final callback = (String label) => label.i18n; }',
      ),
      throwsFormatException,
    );
  });

  test('does not leak a loop or catch parameter outside its scope', () {
    expect(
      extractI18nStrings('''
const label = 'Outer';
void f() {
  for (final label in labels) { print(label); }
  try {} catch (label) { print(label); }
  label.i18n;
}
'''),
      <String>{'Outer'},
    );
  });

  test('does not apply an if-case binding to the else branch', () {
    expect(
      extractI18nStrings('''
const label = 'Outer';
void f() {
  if (value case final String label) {
    print(label);
  } else {
    label.i18n;
  }
}
'''),
      <String>{'Outer'},
    );
  });

  test(
    'rejects imported constants, cycles, interpolation and runtime calls',
    () {
      const String shadowedClass =
          "class Labels { static const title = 'Class'; } "
          'void f(Object Labels) { Labels.title.i18n; }';
      for (final String fixture in <String>[
        "import 'labels.dart' as labels; void f() { labels.title.i18n; }",
        'const a = b; const b = a; void f() { a.i18n; }',
        r"void f(String name) { 'Hello $name'.i18n; }",
        'void f() { makeLabel().i18n; }',
        "void f() { ''.i18n; }",
        shadowedClass,
      ]) {
        expect(
          () => extractI18nStrings(fixture),
          throwsFormatException,
          reason: fixture,
        );
      }
    },
  );

  test(
    'getter cascades and formatted method tearoffs retain their sources',
    () {
      expect(
        extractI18nStrings('''
void f() {
  'Cascade'..i18n;
  final formatter = 'Hello {name}'.i18nWith;
}
'''),
        <String>{'Cascade', 'Hello {name}'},
      );
    },
  );

  test('reports source file, line and column for dynamic targets', () {
    expect(
      () => extractI18nStrings(
        'void f(String value) {\n  value.i18n;\n}\n',
        path: 'lib/example.dart',
      ),
      throwsA(
        isA<FormatException>().having(
          (FormatException error) => error.message,
          'message',
          allOf(
            startsWith('lib/example.dart:2:3:'),
            contains('same-file const'),
            contains('.i18nWith'),
          ),
        ),
      ),
    );
  });

  test(
    'rejects malformed Dart instead of silently producing a partial index',
    () {
      expect(
        () => extractI18nStrings(
          "void f() { 'Language'.i18n;",
          path: 'lib/broken.dart',
        ),
        throwsA(
          isA<FormatException>().having(
            (FormatException error) => error.message,
            'message',
            allOf(
              startsWith('lib/broken.dart:'),
              contains('Invalid Dart syntax'),
            ),
          ),
        ),
      );
    },
  );
}

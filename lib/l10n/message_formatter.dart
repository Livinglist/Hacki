import 'package:intl/intl.dart';

/// Formats the ICU subset used by Hacki: named arguments and cardinal plurals.
/// Apostrophes remain literal. Unsupported formats fail instead of guessing.
abstract final class MessageFormatter {
  static final Map<String, _Message> _cache = <String, _Message>{};

  static Set<String> validate(String template) =>
      _message(template).requiredArguments;

  static Set<String> pluralArguments(String template) =>
      _message(template).pluralArguments;

  static String format(
    String template,
    Map<String, Object> arguments, {
    required String locale,
  }) {
    final _Message message = _message(template);
    for (final String name in message.requiredArguments) {
      if (!arguments.containsKey(name)) {
        throw ArgumentError('Missing message argument: $name');
      }
    }
    for (final String name in message.pluralArguments) {
      final Object? value = arguments[name];
      if (value is! num || !value.isFinite) {
        throw ArgumentError.value(value, name, 'Must be a finite number');
      }
    }
    return _render(message.nodes, arguments, locale, null);
  }

  static _Message _message(String template) =>
      _cache.putIfAbsent(template, () => _Parser(template).parse());
}

class _Message {
  const _Message(this.nodes, this.requiredArguments, this.pluralArguments);

  final List<_Node> nodes;
  final Set<String> requiredArguments;
  final Set<String> pluralArguments;
}

sealed class _Node {
  const _Node();

  String render(Map<String, Object> arguments, String locale, num? pluralCount);
}

class _Text extends _Node {
  const _Text(this.text);

  final String text;

  @override
  String render(
    Map<String, Object> arguments,
    String locale,
    num? pluralCount,
  ) {
    if (pluralCount == null || !text.contains('#')) return text;
    return text.replaceAll(
      '#',
      NumberFormat.decimalPattern(locale).format(pluralCount),
    );
  }
}

class _Argument extends _Node {
  const _Argument(this.name);

  final String name;

  @override
  String render(
    Map<String, Object> arguments,
    String locale,
    num? pluralCount,
  ) => arguments[name].toString();
}

class _Plural extends _Node {
  const _Plural(this.name, this.categories, this.exactCases);

  final String name;
  final Map<String, List<_Node>> categories;
  final Map<num, List<_Node>> exactCases;

  @override
  String render(
    Map<String, Object> arguments,
    String locale,
    num? pluralCount,
  ) {
    final num count = arguments[name]! as num;
    final List<_Node>? exact = exactCases[count];
    if (exact != null) return _render(exact, arguments, locale, count);
    final String category = Intl.pluralLogic<String>(
      count,
      zero: categories.containsKey('zero') ? 'zero' : null,
      one: categories.containsKey('one') ? 'one' : null,
      two: categories.containsKey('two') ? 'two' : null,
      few: categories.containsKey('few') ? 'few' : null,
      many: categories.containsKey('many') ? 'many' : null,
      other: 'other',
      locale: locale,
      useExplicitNumberCases: false,
    );
    return _render(categories[category]!, arguments, locale, count);
  }
}

String _render(
  List<_Node> nodes,
  Map<String, Object> arguments,
  String locale,
  num? pluralCount,
) => nodes
    .map((_Node node) => node.render(arguments, locale, pluralCount))
    .join();

class _Parser {
  _Parser(this.template);

  final String template;
  int position = 0;
  final Set<String> _requiredArguments = <String>{};
  final Set<String> _pluralArguments = <String>{};

  static final RegExp _argumentName = RegExp(r'^[A-Za-z][A-Za-z0-9_]*$');
  static const Set<String> _categories = <String>{
    'zero',
    'one',
    'two',
    'few',
    'many',
    'other',
  };

  _Message parse() {
    final List<_Node> nodes = _nodes(nested: false);
    return _Message(
      List<_Node>.unmodifiable(nodes),
      Set<String>.unmodifiable(_requiredArguments),
      Set<String>.unmodifiable(_pluralArguments),
    );
  }

  List<_Node> _nodes({required bool nested}) {
    final List<_Node> result = <_Node>[];
    final StringBuffer text = StringBuffer();
    void flushText() {
      if (text.isEmpty) return;
      result.add(_Text(text.toString()));
      text.clear();
    }

    while (position < template.length) {
      final String char = template[position];
      if (char == '}') {
        if (!nested) _fail('Unexpected closing brace');
        flushText();
        return result;
      }
      if (char == '{') {
        flushText();
        result.add(_argument());
      } else {
        text.write(char);
        position++;
      }
    }
    if (nested) _fail('Unclosed plural option');
    flushText();
    return result;
  }

  _Node _argument() {
    _expect('{');
    final String name = _until(<String>{',', '}'}).trim();
    if (!_argumentName.hasMatch(name)) _fail('Invalid argument name: $name');
    _requiredArguments.add(name);
    if (_peek == '}') {
      position++;
      return _Argument(name);
    }
    _expect(',');
    final String format = _until(<String>{',', '}'}).trim();
    if (format != 'plural') _fail('Unsupported message format: $format');
    _pluralArguments.add(name);
    _expect(',');
    final Map<String, List<_Node>> categories = <String, List<_Node>>{};
    final Map<num, List<_Node>> exactCases = <num, List<_Node>>{};
    while (true) {
      _skipWhitespace();
      if (_peek == '}') break;
      final String selector = _selector();
      _skipWhitespace();
      _expect('{');
      final List<_Node> body = _nodes(nested: true);
      _expect('}');
      if (selector.startsWith('=')) {
        final num? number = num.tryParse(selector.substring(1));
        if (number == null || !number.isFinite) {
          _fail('Invalid exact plural selector: $selector');
        }
        if (exactCases.containsKey(number)) _fail('Duplicate plural selector');
        exactCases[number] = body;
      } else {
        if (!_categories.contains(selector)) {
          _fail('Unsupported plural selector: $selector');
        }
        if (categories.containsKey(selector)) {
          _fail('Duplicate plural selector');
        }
        categories[selector] = body;
      }
    }
    _expect('}');
    if (!categories.containsKey('other')) {
      _fail('Plural requires an other case');
    }
    return _Plural(name, categories, exactCases);
  }

  String _selector() {
    final int start = position;
    while (position < template.length &&
        template[position] != '{' &&
        template[position].trim().isNotEmpty) {
      if (template[position] == '}') _fail('Plural option requires a body');
      position++;
    }
    if (position == start) _fail('Missing plural selector');
    return template.substring(start, position);
  }

  String _until(Set<String> delimiters) {
    final int start = position;
    while (position < template.length &&
        !delimiters.contains(template[position])) {
      position++;
    }
    if (position == template.length) _fail('Unclosed message argument');
    return template.substring(start, position);
  }

  String? get _peek => position < template.length ? template[position] : null;

  void _skipWhitespace() {
    while (_peek != null && _peek!.trim().isEmpty) {
      position++;
    }
  }

  void _expect(String value) {
    if (_peek != value) _fail('Expected $value');
    position++;
  }

  Never _fail(String message) =>
      throw FormatException(message, template, position);
}

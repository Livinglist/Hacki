import 'dart:convert';
import 'dart:io';

import 'package:hacki/models/changelog_entry.dart';

import 'i18n/catalog_sync.dart';
import 'i18n/openai_translator.dart';
import 'i18n/source_index.dart';

Future<void> main(List<String> arguments) async {
  OpenAiTranslator? translator;
  try {
    final _Options options = _Options.parse(arguments);
    final Directory root = Directory.current;
    final SourceSnapshot snapshot = await collectSources(
      root: root,
      base: options.base,
      head: options.head,
      all: options.all,
    );
    // Bundled highlights live outside Dart. Published Markdown stays verbatim.
    final Set<String> sources = snapshot.sources;
    final String history = File(ChangelogEntry.assetPath).readAsStringSync();
    for (final ChangelogEntry entry in ChangelogEntry.parse(history)) {
      if (entry.publishedAt == null) {
        for (final (:String text, prefix: _) in entry.noteLines(
          includeAndroid: true,
          includeIos: true,
        )) {
          if (text.isNotEmpty) sources.add(text);
        }
      }
    }
    stdout.writeln(
      'Parsed ${snapshot.parsedFiles} '
      '${snapshot.fullScan ? 'app' : 'changed app'} Dart files; '
      '${sources.length} original strings.',
    );
    final Map<String, Map<String, String>> catalogs = _readCatalogs(root);
    final CatalogPlan plan = await planCatalogSync(
      sources: sources,
      catalogs: catalogs,
      translate: options.check
          ? null
          : (String language, List<String> sources) async {
              if (translator == null) {
                final String key =
                    Platform.environment['TRANSLATION_API_KEY'] ?? '';
                if (key.trim().isEmpty) {
                  throw StateError(
                    'New strings need translation. Configure the '
                    'TRANSLATION_API_KEY repository secret '
                    'or environment variable.',
                  );
                }
                translator = OpenAiTranslator(
                  apiKey: key,
                  model:
                      Platform.environment['TRANSLATION_MODEL'] ??
                      'gpt-4.1-mini',
                );
              }
              stdout.writeln(
                'Translating ${sources.length} new strings into $language.',
              );
              return translator!.translate(
                language: language,
                sources: sources,
              );
            },
    );
    final Map<String, String> outputs = <String, String>{
      sourceIndexPath: snapshot.encode(),
      for (final MapEntry<String, Map<String, String>> entry
          in plan.catalogs.entries)
        'lib/l10n/translations/${entry.key}.json': encodeCatalog(entry.value),
    };
    final List<String> changed = outputs.keys.where((String path) {
      final File file = File('${root.path}/$path');
      return !file.existsSync() || file.readAsStringSync() != outputs[path];
    }).toList();
    final int missingCount = plan.missing.values.fold<int>(
      0,
      (int n, List<String> values) => n + values.length,
    );
    if (options.check) {
      if (changed.isNotEmpty || plan.needsTranslation) {
        stderr
          ..writeln(
            'Translation synchronization is required '
            '(${changed.length} files; $missingCount missing translations).',
          )
          ..writeln(
            'Run the trusted translation workflow or '
            'dart run tool/sync_i18n.dart --all with TRANSLATION_API_KEY.',
          );
        exitCode = 1;
      } else {
        final ProcessResult generated = await _generate(check: true);
        if (generated.exitCode != 0) {
          stderr
            ..write(generated.stdout)
            ..write(generated.stderr);
          exitCode = generated.exitCode;
        } else {
          stdout.writeln(
            'Translation catalogs, source index and generated lookups '
            'are synchronized.',
          );
        }
      }
      return;
    }
    await _writeTransaction(outputs);
    stdout.writeln(
      'Updated ${changed.length} catalog/index files; generated app lookups.',
    );
  } on Object catch (error) {
    stderr.writeln('Translation synchronization failed: $error');
    exitCode = 1;
  } finally {
    translator?.close();
  }
}

Map<String, Map<String, String>> _readCatalogs(Directory root) {
  final Directory directory = Directory('${root.path}/lib/l10n/translations');
  final Map<String, Map<String, String>> result =
      <String, Map<String, String>>{};
  for (final File file in directory.listSync().whereType<File>()) {
    if (!file.path.endsWith('.json')) continue;
    final String language = file.uri.pathSegments.last.split('.').first;
    if (!RegExp(r'^[a-z]{2,3}(?:_[A-Z]{2})?$').hasMatch(language)) {
      throw FormatException('Invalid translation language: $language');
    }
    final Object? decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map<String, dynamic> ||
        decoded.values.any((dynamic v) => v is! String)) {
      throw FormatException('Invalid translation catalog: ${file.path}');
    }
    result[language] = decoded.cast<String, String>();
  }
  if (!result.containsKey('en')) {
    throw const FormatException('Missing English source catalog');
  }
  return result;
}

Future<ProcessResult> _generate({bool check = false}) => Process.run(
  Platform.resolvedExecutable,
  <String>['tool/generate_i18n.dart', if (check) '--check'],
);

Future<void> _writeTransaction(Map<String, String> outputs) async {
  const String generated = 'lib/l10n/catalogs.g.dart';
  final Map<String, String?> previous = <String, String?>{
    for (final String path in <String>{...outputs.keys, generated})
      path: File(path).existsSync() ? File(path).readAsStringSync() : null,
  };
  try {
    for (final MapEntry<String, String> entry in outputs.entries) {
      final File file = File(entry.key);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(entry.value);
    }
    final ProcessResult result = await _generate();
    if (result.exitCode != 0) {
      throw StateError('Catalog generation failed: ${result.stderr}');
    }
  } on Object {
    for (final MapEntry<String, String?> entry in previous.entries) {
      final File file = File(entry.key);
      if (entry.value == null) {
        if (file.existsSync()) file.deleteSync();
      } else {
        file.writeAsStringSync(entry.value!);
      }
    }
    rethrow;
  }
}

class _Options {
  const _Options({
    required this.all,
    required this.check,
    this.base,
    this.head,
  });

  factory _Options.parse(List<String> arguments) {
    bool all = false;
    bool check = false;
    String? base;
    String? head;
    for (int i = 0; i < arguments.length; i++) {
      switch (arguments[i]) {
        case '--all':
          all = true;
        case '--check':
          check = true;
        case '--base':
          if (++i >= arguments.length) {
            throw const FormatException('--base requires a commit');
          }
          base = arguments[i];
        case '--head':
          if (++i >= arguments.length) {
            throw const FormatException('--head requires a commit');
          }
          head = arguments[i];
        default:
          throw FormatException('Unknown argument: ${arguments[i]}');
      }
    }
    return _Options(all: all, check: check, base: base, head: head);
  }
  final bool all;
  final bool check;
  final String? base;
  final String? head;
}

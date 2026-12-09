import 'dart:convert';
import 'dart:io';

import 'source_scanner.dart';

const String sourceIndexPath = 'tool/i18n/source_index.json';

class SourceSnapshot {
  const SourceSnapshot(
    this.files, {
    required this.revision,
    required this.parsedFiles,
    required this.fullScan,
  });

  final Map<String, List<String>> files;
  final String revision;
  final int parsedFiles;
  final bool fullScan;

  Set<String> get sources => files.values.expand((List<String> v) => v).toSet();

  String encode() {
    final Map<String, Object> data = <String, Object>{
      'version': 2,
      'revision': revision,
      'files': files,
    };
    return '${const JsonEncoder.withIndent('  ').convert(data)}\n';
  }
}

Future<SourceSnapshot> collectSources({
  required Directory root,
  String? base,
  String? head,
  bool all = false,
}) async {
  final String? currentHead = await _resolve(root, 'HEAD');
  final String? headSha = head == null
      ? currentHead
      : await _resolve(root, head);
  if (headSha == null) throw const FormatException('Invalid head commit');
  if (headSha != currentHead) {
    throw const FormatException(
      'Checkout the requested head before syncing translations',
    );
  }

  final File indexFile = File('${root.path}/$sourceIndexPath');
  Map<String, List<String>> index = <String, List<String>>{};
  SourceSnapshot? checkpoint;
  bool full = all || base == null || !indexFile.existsSync();
  if (indexFile.existsSync()) {
    try {
      checkpoint = _readIndex(indexFile);
    } on FormatException {
      // An explicit full audit can also repair a malformed generated index.
      if (!full) rethrow;
    }
  }
  final String? indexedSha = checkpoint == null
      ? null
      : await _resolve(root, checkpoint.revision);
  final Set<String> changed = <String>{};
  if (!full) {
    final String? baseSha = await _resolve(root, base);
    if (baseSha == null || indexedSha == null) {
      // Missing history or an older index schema must not lose existing uses.
      full = true;
    } else {
      final Set<String> eventChanges = await _changedPaths(
        root,
        baseSha,
        headSha,
      );
      if (eventChanges.contains(sourceIndexPath)) {
        full = true; // Do not trust manual edits to the generated source index.
      } else {
        // A prior run can be canceled or fail before saving its index. Diff
        // from the last indexed source revision, not merely event.before.
        changed.addAll(
          await _changedSinceCheckpoint(root, indexedSha, headSha),
        );
        if (changed.any(_changesExtraction)) full = true;
      }
    }
  }
  if (full) {
    changed
      ..clear()
      ..addAll(
        (await _git(root, <String>[
          'ls-files',
          '-z',
          '--cached',
          '--others',
          '--exclude-standard',
          '--',
          'lib',
        ])).split('\u0000').where((String path) => path.isNotEmpty),
      );
  } else {
    index = <String, List<String>>{...checkpoint!.files};
  }

  int parsed = 0;
  for (final String path in changed.toList()..sort()) {
    if (!_isSource(path)) continue;
    final File file = File('${root.path}/$path');
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      index.remove(path);
      continue;
    }
    final Set<String> values = extractI18nStrings(
      file.readAsStringSync(),
      path: path,
    );
    parsed++;
    if (values.isEmpty) {
      index.remove(path);
    } else {
      index[path] = values.toList()..sort();
    }
  }
  // Full audits must not create revision-only bot commits either. A squash
  // merge can remove the saved revision from history without changing keys.
  // Preserve identical indexes; an unavailable revision simply keeps future
  // scans on the safe full-audit path until the per-file keys actually change.
  final bool unchanged =
      checkpoint != null && _sameFiles(checkpoint.files, index);
  return SourceSnapshot(
    <String, List<String>>{
      for (final String path in index.keys.toList()..sort()) path: index[path]!,
    },
    revision: unchanged ? checkpoint.revision : headSha,
    parsedFiles: parsed,
    fullScan: full,
  );
}

bool _changesExtraction(String path) =>
    path == 'tool/sync_i18n.dart' ||
    (path.startsWith('tool/i18n/') && path != sourceIndexPath);

bool _isSource(String path) =>
    path.startsWith('lib/') &&
    path.endsWith('.dart') &&
    !path.endsWith('.g.dart') &&
    !path.split('/').contains('..');

SourceSnapshot? _readIndex(File file) {
  final Object? decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Invalid i18n source index; run --all');
  }
  if (decoded['version'] != 2 || decoded['revision'] is! String) return null;
  if (decoded['files'] is! Map<String, dynamic>) {
    throw const FormatException('Invalid i18n source index; run --all');
  }
  final Map<String, List<String>> result = <String, List<String>>{};
  for (final MapEntry<String, dynamic> entry
      in (decoded['files'] as Map<String, dynamic>).entries) {
    if (!_isSource(entry.key) ||
        entry.value is! List<dynamic> ||
        (entry.value as List<dynamic>).any(
          (dynamic value) => value is! String,
        )) {
      throw const FormatException('Invalid entry in i18n source index');
    }
    result[entry.key] = (entry.value as List<dynamic>).cast<String>().toList()
      ..sort();
  }
  return SourceSnapshot(
    result,
    revision: decoded['revision'] as String,
    parsedFiles: 0,
    fullScan: false,
  );
}

bool _sameFiles(Map<String, List<String>> a, Map<String, List<String>> b) {
  if (a.length != b.length) return false;
  for (final MapEntry<String, List<String>> entry in a.entries) {
    final List<String>? values = b[entry.key];
    if (values == null || values.length != entry.value.length) return false;
    for (int i = 0; i < values.length; i++) {
      if (values[i] != entry.value[i]) return false;
    }
  }
  return true;
}

Future<Set<String>> _changedSinceCheckpoint(
  Directory root,
  String base,
  String head,
) async {
  // A local sync can index uncommitted edits while recording the preceding
  // HEAD. Include paths touched by intervening commits so a later revert back
  // to that HEAD is not hidden by a net diff, even after canceled sync runs.
  final Set<String> changed = await _changedPaths(root, base, head);
  changed.addAll(
    (await _git(root, <String>[
      'log',
      '--format=',
      '--name-only',
      '-z',
      '--no-renames',
      '--full-history',
      '-m',
      '$base..$head',
      '--',
      'lib',
      'tool',
    ])).split('\u0000').where((String path) => path.isNotEmpty),
  );
  return changed;
}

Future<Set<String>> _changedPaths(
  Directory root,
  String base,
  String head,
) async {
  final List<String> fields = (await _git(root, <String>[
    'diff',
    '--name-status',
    '-z',
    '--find-renames',
    base,
    head,
  ])).split('\u0000');
  final Set<String> result = <String>{};
  int i = 0;
  while (i < fields.length && fields[i].isNotEmpty) {
    final String status = fields[i++];
    result.add(fields[i++]);
    if (status.startsWith('R') || status.startsWith('C')) {
      result.add(fields[i++]);
    }
  }
  return result;
}

Future<String?> _resolve(Directory root, String ref) async {
  final ProcessResult result = await Process.run('git', <String>[
    'rev-parse',
    '--verify',
    '--end-of-options',
    '$ref^{commit}',
  ], workingDirectory: root.path);
  return result.exitCode == 0 ? (result.stdout as String).trim() : null;
}

Future<String> _git(Directory root, List<String> arguments) async {
  final ProcessResult result = await Process.run(
    'git',
    arguments,
    workingDirectory: root.path,
  );
  if (result.exitCode != 0) {
    throw StateError(
      'git ${arguments.first} failed while reading source changes',
    );
  }
  return result.stdout as String;
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/i18n/source_index.dart';

void main() {
  late _Repository repository;
  late String base;

  setUp(() async {
    repository = await _Repository.create();
    addTearDown(() => repository.root.deleteSync(recursive: true));
    repository
      ..write('lib/a.dart', "void a() { 'Shared'.i18n; 'A only'.i18n; }")
      ..write('lib/b.dart', "void b() { 'Shared'.i18n; 'B only'.i18n; }");
    await repository.commit('initial source');
    final SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      all: true,
    );
    repository.write(sourceIndexPath, snapshot.encode());
    base = await repository.commit('bootstrap source index');
  });

  test(
    'full bootstrap scans sources and encodes a stable sorted index',
    () async {
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        all: true,
      );

      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
      expect(snapshot.files.keys, <String>['lib/a.dart', 'lib/b.dart']);
      expect(snapshot.files['lib/a.dart'], <String>['A only', 'Shared']);
      final Map<String, dynamic> encoded =
          jsonDecode(snapshot.encode()) as Map<String, dynamic>;
      expect(encoded['version'], 2);
      expect(
        snapshot.encode(),
        File(repository.path(sourceIndexPath)).readAsStringSync(),
      );
      expect(encoded['files'], snapshot.files);
    },
  );

  test('incremental synchronization parses only changed Dart source', () async {
    repository.write('lib/a.dart', "void a() { 'New A'.i18n; }");
    final String head = await repository.commit('change one source');
    final SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      base: base,
      head: head,
    );

    expect(snapshot.fullScan, isFalse);
    expect(snapshot.parsedFiles, 1);
    expect(snapshot.files['lib/a.dart'], <String>['New A']);
    expect(snapshot.files['lib/b.dart'], <String>['B only', 'Shared']);
    expect(snapshot.sources, <String>{'New A', 'B only', 'Shared'});
    expect(snapshot.sources, isNot(contains('A only')));
    expect(snapshot.revision, head);
  });

  test('shared keys remain until their final app usage is removed', () async {
    repository.write('lib/a.dart', "void a() { 'A only'.i18n; }");
    String head = await repository.commit('remove first shared usage');
    SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      base: base,
      head: head,
    );
    expect(snapshot.sources, contains('Shared'));
    expect(snapshot.revision, head);

    repository.write(sourceIndexPath, snapshot.encode());
    base = await repository.commit('persist first incremental index');
    repository.write('lib/b.dart', "void b() { 'B only'.i18n; }");
    head = await repository.commit('remove final shared usage');
    snapshot = await collectSources(
      root: repository.root,
      base: base,
      head: head,
    );
    expect(snapshot.fullScan, isFalse);
    expect(snapshot.parsedFiles, 1);
    expect(snapshot.sources, <String>{'A only', 'B only'});
    expect(snapshot.revision, head);
  });

  test(
    'renames and deletions update source ownership without stale keys',
    () async {
      await repository.git(<String>[
        'mv',
        'lib/a.dart',
        'lib/renamed source.dart',
      ]);
      String head = await repository.commit('rename source with a space');
      SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );
      expect(snapshot.parsedFiles, 1);
      expect(snapshot.files, isNot(contains('lib/a.dart')));
      expect(snapshot.files['lib/renamed source.dart'], <String>[
        'A only',
        'Shared',
      ]);

      repository.write(sourceIndexPath, snapshot.encode());
      base = await repository.commit('persist rename index');
      File(repository.path('lib/renamed source.dart')).deleteSync();
      head = await repository.commit('delete renamed source');
      snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );
      expect(snapshot.parsedFiles, 0);
      expect(snapshot.fullScan, isFalse);
      expect(snapshot.files.keys, <String>['lib/b.dart']);
      expect(snapshot.sources, <String>{'B only', 'Shared'});
    },
  );

  test(
    'unrelated, test and generated file changes parse no app sources',
    () async {
      repository
        ..write('README.md', 'Changed documentation')
        ..write('test/example.dart', "void f() { 'Test only'.i18n; }")
        ..write('lib/generated.g.dart', "void f() { 'Generated'.i18n; }");
      final String head = await repository.commit('change unrelated files');
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );

      expect(snapshot.fullScan, isFalse);
      expect(snapshot.parsedFiles, 0);
      expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
    },
  );

  test(
    'failed or canceled earlier pushes are caught by the checkpoint',
    () async {
      repository.write(
        'lib/a.dart',
        "void a() { 'Added by unsynced A'.i18n; }",
      );
      final String unsynced = await repository.commit('source A without sync');
      repository.write('lib/b.dart', "void b() { 'Added by B'.i18n; }");
      final String head = await repository.commit('source B before A synced');

      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: unsynced,
        head: head,
      );

      expect(snapshot.fullScan, isFalse);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.sources, <String>{'Added by unsynced A', 'Added by B'});
      expect(snapshot.revision, head);
    },
  );

  test('unrelated pushes do not create index-only commits', () async {
    final String original = File(
      repository.path(sourceIndexPath),
    ).readAsStringSync();
    repository.write('README.md', 'First documentation change');
    final String first = await repository.commit('documentation A');
    SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      base: base,
      head: first,
    );
    expect(snapshot.encode(), original);

    repository.write('README.md', 'Second documentation change');
    final String second = await repository.commit('documentation B');
    snapshot = await collectSources(
      root: repository.root,
      base: first,
      head: second,
    );
    expect(snapshot.encode(), original);
    expect(snapshot.parsedFiles, 0);
  });

  test('unchanged manual audits do not create index-only commits', () async {
    final String original = File(
      repository.path(sourceIndexPath),
    ).readAsStringSync();
    repository.write('README.md', 'Documentation after the last source sync');
    await repository.commit('documentation before manual audit');

    for (final bool all in <bool>[true, false]) {
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        all: all,
      );
      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.encode(), original);
    }
  });

  test(
    'a committed local sync does not cause a revision-only follow-up',
    () async {
      repository.write('lib/a.dart', "void a() { 'New A'.i18n; }");
      final String sourceHead = await repository.commit(
        'change a source locally',
      );
      final SourceSnapshot local = await collectSources(
        root: repository.root,
        all: true,
      );
      expect(local.revision, sourceHead);
      repository.write(sourceIndexPath, local.encode());
      final String head = await repository.commit(
        'commit locally synced index',
      );

      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );

      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.encode(), local.encode());
    },
  );

  for (final bool delayed in <bool>[false, true]) {
    test(
      delayed
          ? 'a canceled revert sync is recovered after an unrelated push'
          : 'a reverted source is reparsed after syncing before its commit',
      () async {
        final String originalSource = File(
          repository.path('lib/a.dart'),
        ).readAsStringSync();
        repository.write('lib/a.dart', "void a() { 'New A'.i18n; }");
        final SourceSnapshot local = await collectSources(
          root: repository.root,
          all: true,
        );
        expect(local.revision, base);
        repository.write(sourceIndexPath, local.encode());
        final String synced = await repository.commit(
          'commit source and locally synced index together',
        );

        final SourceSnapshot verified = await collectSources(
          root: repository.root,
          base: base,
          head: synced,
        );
        expect(verified.fullScan, isTrue);
        expect(verified.encode(), local.encode());

        repository.write('lib/a.dart', originalSource);
        final String reverted = await repository.commit('revert the source');
        String head = reverted;
        if (delayed) {
          // The revert's canceled workflow never persisted a new index.
          repository.write('README.md', 'Unrelated push after the revert');
          head = await repository.commit('documentation after canceled sync');
        }
        final SourceSnapshot snapshot = await collectSources(
          root: repository.root,
          base: delayed ? reverted : synced,
          head: head,
        );

        expect(snapshot.fullScan, isFalse);
        expect(snapshot.parsedFiles, 1);
        expect(snapshot.files['lib/a.dart'], <String>['A only', 'Shared']);
        expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
        expect(snapshot.revision, head);
      },
    );
  }

  test(
    'ownership changes advance revision without new translation keys',
    () async {
      repository
        ..write('lib/a.dart', "void a() { 'A only'.i18n; }")
        ..write('lib/c.dart', "void c() { 'Shared'.i18n; }");
      final String head = await repository.commit(
        'move an existing string use',
      );

      for (final bool all in <bool>[false, true]) {
        final SourceSnapshot snapshot = await collectSources(
          root: repository.root,
          base: base,
          head: head,
          all: all,
        );
        expect(snapshot.fullScan, all);
        expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
        expect(snapshot.files['lib/a.dart'], <String>['A only']);
        expect(snapshot.files['lib/c.dart'], <String>['Shared']);
        expect(snapshot.revision, head);
      }
    },
  );

  test(
    'old index schemas safely rebuild instead of trusting cached uses',
    () async {
      repository.write(
        sourceIndexPath,
        jsonEncode(<String, Object>{'version': 1, 'files': <String, Object>{}}),
      );
      final String head = await repository.commit('old source index');
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: head,
        head: head,
      );
      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
      expect(snapshot.revision, head);
    },
  );

  test('an explicit full audit repairs a malformed index', () async {
    repository.write(sourceIndexPath, '{');
    final String head = await repository.commit('malformed generated index');
    final SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      all: true,
    );

    expect(snapshot.fullScan, isTrue);
    expect(snapshot.parsedFiles, 2);
    expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
    expect(snapshot.revision, head);
  });

  test('an unavailable revision audits without an index-only update', () async {
    final SourceSnapshot original = await collectSources(
      root: repository.root,
      all: true,
    );
    final SourceSnapshot stale = SourceSnapshot(
      original.files,
      revision: '0000000000000000000000000000000000000000',
      parsedFiles: 0,
      fullScan: false,
    );
    repository.write(sourceIndexPath, stale.encode());
    final String head = await repository.commit('unavailable indexed revision');
    final SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      base: head,
      head: head,
    );
    expect(snapshot.fullScan, isTrue);
    expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
    expect(snapshot.files, original.files);
    expect(snapshot.encode(), stale.encode());
  });

  test(
    'a fresh clone after squash retains its index and detects later changes',
    () async {
      await repository.git(<String>['checkout', '-b', 'feature']);
      repository.write('lib/a.dart', "void a() { 'Squashed A'.i18n; }");
      final String featureSource = await repository.commit('feature source');
      final SourceSnapshot synced = await collectSources(
        root: repository.root,
        all: true,
      );
      expect(synced.revision, featureSource);
      repository.write(sourceIndexPath, synced.encode());
      await repository.commit('sync feature index');
      await repository.git(<String>['checkout', 'main']);
      await repository.git(<String>['merge', '--squash', 'feature']);
      final String squash = await repository.commit('squash feature');
      await repository.git(<String>['branch', '-D', 'feature']);

      final Directory cloneRoot = Directory.systemTemp.createTempSync(
        'hacki-i18n-squashed-clone-',
      );
      addTearDown(() => cloneRoot.deleteSync(recursive: true));
      final ProcessResult cloned = await Process.run('git', <String>[
        'clone',
        // A local clone would copy unreachable feature commits as well.
        '--no-local',
        '--single-branch',
        '--branch',
        'main',
        repository.root.path,
        cloneRoot.path,
      ]);
      expect(cloned.exitCode, 0, reason: '${cloned.stderr}');
      final _Repository fresh = _Repository(cloneRoot);
      final ProcessResult indexedCommit = await Process.run('git', <String>[
        'rev-parse',
        '--verify',
        '--end-of-options',
        '$featureSource^{commit}',
      ], workingDirectory: cloneRoot.path);
      expect(indexedCommit.exitCode, isNot(0));

      SourceSnapshot snapshot = await collectSources(
        root: fresh.root,
        base: base,
        head: squash,
      );
      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.encode(), synced.encode());

      fresh.write('README.md', 'Unrelated change after squash');
      final String unrelated = await fresh.commit('documentation after squash');
      snapshot = await collectSources(
        root: fresh.root,
        base: squash,
        head: unrelated,
      );
      expect(snapshot.fullScan, isTrue);
      expect(snapshot.encode(), synced.encode());

      fresh.write('lib/a.dart', "void a() { 'After squash'.i18n; }");
      File(fresh.path('lib/b.dart')).deleteSync();
      final String changed = await fresh.commit('replace sources after squash');
      snapshot = await collectSources(
        root: fresh.root,
        base: unrelated,
        head: changed,
      );
      expect(snapshot.fullScan, isTrue);
      expect(snapshot.sources, <String>{'After squash'});
      expect(snapshot.files.keys, <String>['lib/a.dart']);
      expect(snapshot.revision, changed);

      final String updatedIndex = snapshot.encode();
      fresh.write(sourceIndexPath, updatedIndex);
      final String persisted = await fresh.commit('save updated source index');
      fresh.write('README.md', 'Another unrelated change');
      final String last = await fresh.commit('documentation after source sync');
      snapshot = await collectSources(
        root: fresh.root,
        base: persisted,
        head: last,
      );
      expect(snapshot.fullScan, isFalse);
      expect(snapshot.parsedFiles, 0);
      expect(snapshot.encode(), updatedIndex);
    },
  );

  test('manual source-index edits trigger a safe full audit', () async {
    final SourceSnapshot tampered = SourceSnapshot(
      <String, List<String>>{
        'lib/a.dart': <String>['A only', 'Shared'],
      },
      revision: base,
      parsedFiles: 0,
      fullScan: false,
    );
    repository.write(sourceIndexPath, tampered.encode());
    final String head = await repository.commit('change only generated index');
    final SourceSnapshot snapshot = await collectSources(
      root: repository.root,
      base: base,
      head: head,
    );

    expect(snapshot.fullScan, isTrue);
    expect(snapshot.parsedFiles, 2);
    expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
  });

  test(
    'extraction tooling changes audit without rewriting an identical index',
    () async {
      final String original = File(
        repository.path(sourceIndexPath),
      ).readAsStringSync();
      repository.write(
        'tool/i18n/source_scanner.dart',
        '// new extraction rules',
      );
      final String head = await repository.commit('change extraction rules');
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );

      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.sources, <String>{'Shared', 'A only', 'B only'});
      expect(snapshot.encode(), original);
    },
  );

  test(
    'an unavailable before commit falls back to a complete source scan',
    () async {
      repository.write('lib/a.dart', "void a() { 'Replacement'.i18n; }");
      final String head = await repository.commit(
        'unavailable previous history',
      );
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: '0000000000000000000000000000000000000000',
        head: head,
      );

      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
      expect(snapshot.sources, <String>{'Replacement', 'B only', 'Shared'});
    },
  );

  test(
    'missing index bootstraps safely even for an incremental request',
    () async {
      File(repository.path(sourceIndexPath)).deleteSync();
      final String head = await repository.commit('remove source index');
      final SourceSnapshot snapshot = await collectSources(
        root: repository.root,
        base: base,
        head: head,
      );

      expect(snapshot.fullScan, isTrue);
      expect(snapshot.parsedFiles, 2);
    },
  );

  test(
    'a dynamic-source parse error never writes the committed index',
    () async {
      final String before = File(
        repository.path(sourceIndexPath),
      ).readAsStringSync();
      repository.write('lib/a.dart', 'void a(String value) { value.i18n; }');
      final String head = await repository.commit(
        'introduce unsupported source',
      );

      await expectLater(
        collectSources(root: repository.root, base: base, head: head),
        throwsFormatException,
      );
      expect(File(repository.path(sourceIndexPath)).readAsStringSync(), before);
    },
  );

  test(
    'a requested head other than the checked out revision is rejected',
    () async {
      repository.write('README.md', 'Head changed');
      await repository.commit('new head');

      await expectLater(
        collectSources(root: repository.root, base: base, head: base),
        throwsA(
          isA<FormatException>().having(
            (FormatException error) => error.message,
            'message',
            contains('Checkout the requested head'),
          ),
        ),
      );
    },
  );
}

class _Repository {
  _Repository(this.root);

  final Directory root;

  static Future<_Repository> create() async {
    final Directory root = Directory.systemTemp.createTempSync(
      'hacki-i18n-source-index-',
    );
    final _Repository result = _Repository(root);
    await result.git(<String>['init', '--initial-branch=main']);
    return result;
  }

  String path(String relative) => '${root.path}/$relative';

  void write(String relative, String contents) {
    final File file = File(path(relative));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
  }

  Future<String> commit(String message) async {
    await git(<String>['add', '-A']);
    await git(<String>[
      '-c',
      'user.name=I18n fixture',
      '-c',
      'user.email=i18n-fixture@example.invalid',
      '-c',
      'commit.gpgsign=false',
      'commit',
      '-m',
      message,
    ]);
    return (await git(<String>['rev-parse', 'HEAD'])).trim();
  }

  Future<String> git(List<String> arguments) async {
    final ProcessResult result = await Process.run(
      'git',
      arguments,
      workingDirectory: root.path,
    );
    if (result.exitCode != 0) {
      throw StateError('Fixture git command failed: ${result.stderr}');
    }
    return result.stdout as String;
  }
}

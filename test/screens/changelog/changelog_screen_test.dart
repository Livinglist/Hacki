import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/screens/changelog/changelog_notes.dart';
import 'package:hacki/screens/changelog/changelog_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ChangelogBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    expect(key, 'assets/changelog.json');
    const String data = '''
      [
        {"tag":"v2.0","publishedAt":"2026-10-01T00:00:00Z","notes":"## Added"},
        {"tag":"v1.1","publishedAt":"2026-09-01T12:00:00Z","notes":""},
        {"tag":"v1.0","publishedAt":"2026-09-01T01:00:00Z","notes":"- First change"}
      ]
    ''';
    return ByteData.sublistView(utf8.encode(data));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('the bundled history includes published tags and their notes', () async {
    final List<ChangelogEntry> entries = ChangelogEntry.parse(
      await rootBundle.loadString('assets/changelog.json'),
    );
    final Set<String> tags = entries.map((ChangelogEntry e) => e.tag).toSet();
    expect(tags.length, entries.length);
    expect(tags, containsAll(<String>['v0.2.8+1', 'v0.2.32-rc', 'v3.8.2']));
    expect(entries.first.tag, 'v0.1.4');
    expect(entries.first.notes, contains('reader mode'));
    expect(entries.length, greaterThanOrEqualTo(144));
  });

  test('translation preserves Markdown for the selected platforms', () {
    const String url =
        'https://github.com/Livinglist/Hacki/compare/v7.0.0...v7.1.0';
    final ChangelogEntry entry = ChangelogEntry.fromJson(<String, dynamic>{
      'tag': 'v7.1.0',
      'publishedAt': null,
      'notes': '## Added\n\n- Saved stories\n\n**Full Changelog**: $url',
      'androidNotes': '## Android\n\n- Resize widgets',
      'iosNotes': '## iOS\n\n- Medium widgets',
    });
    String render({bool android = false, bool ios = false}) => <String>[
      for (final ChangelogLine line in entry.noteLines(
        includeAndroid: android,
        includeIos: ios,
      ))
        '${line.prefix}${line.text.toUpperCase()}${line.suffix}',
    ].join('\n');
    const String shared = '## ADDED\n\n- SAVED STORIES';
    const String android = '## ANDROID\n\n- RESIZE WIDGETS';
    const String ios = '## IOS\n\n- MEDIUM WIDGETS';
    const String footer = '[FULL CHANGELOG]($url)';
    expect(render(), '$shared\n\n$footer');
    expect(render(android: true), '$shared\n\n$android\n\n$footer');
    expect(render(ios: true), '$shared\n\n$ios\n\n$footer');
    expect(
      render(android: true, ios: true),
      '$shared\n\n$android\n\n$ios\n\n$footer',
    );
  });

  testWidgets('published notes translate text and keep GitHub links intact', (
    WidgetTester tester,
  ) async {
    addTearDown(L10n.reset);
    final ChangelogEntry entry = ChangelogEntry.fromJson(<String, dynamic>{
      'tag': 'v3.2.0',
      'publishedAt': '2026-01-01T00:00:00Z',
      'notes':
          "## What's Changed\n\n"
          '* Bugfixes. (by @ZacBozer in https://github.com/Livinglist/Hacki/pull/560)\n'
          '• Performance improvements.\n\n'
          '**Full Changelog**: https://github.com/Livinglist/Hacki/compare/v3.1.2...v3.2.0',
    });

    Future<String> render(String language) async {
      L10n.languageCode = language;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ChangelogNotes(entry: entry)),
        ),
      );
      return tester.widget<MarkdownBody>(find.byType(MarkdownBody)).data;
    }

    const String pr = '[#560](https://github.com/Livinglist/Hacki/pull/560)';
    const String comparison =
        '(https://github.com/Livinglist/Hacki/compare/v3.1.2...v3.2.0)';
    expect(
      await render('de'),
      '## Was sich geändert hat\n\n'
      '* Fehler behoben. (von @ZacBozer in $pr)\n'
      '• Leistung verbessert.\n\n'
      '[Vollständiges Änderungsprotokoll]$comparison',
    );
    expect(
      find.text('Was sich geändert hat', findRichText: true),
      findsOneWidget,
    );
    expect(await render('en'), contains('Bugfixes. (by @ZacBozer in $pr)'));
    expect(find.text('Full Changelog', findRichText: true), findsOneWidget);
  });

  Future<void> openChangelog(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultAssetBundle(
          bundle: _ChangelogBundle(),
          child: const ChangelogScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the changelog list ignores safe area insets', (
    WidgetTester tester,
  ) async {
    tester.view.padding = const FakeViewPadding(
      left: 12,
      top: 44,
      right: 12,
      bottom: 34,
    );
    addTearDown(tester.view.resetPadding);
    await openChangelog(tester);

    expect(
      tester.getRect(find.byType(ListView)),
      Rect.fromPoints(
        tester.getBottomLeft(find.byType(AppBar)),
        tester.getBottomRight(find.byType(Scaffold)),
      ),
    );
  });

  testWidgets('starts newest first and can reverse the release order', (
    WidgetTester tester,
  ) async {
    await openChangelog(tester);
    double top(String tag) => tester.getTopLeft(find.text(tag)).dy;
    expect(top('v2.0'), lessThan(top('v1.1')));
    expect(top('v1.1'), lessThan(top('v1.0')));
    expect(find.text('Sep 1, 2026'), findsNWidgets(2));
    expect(find.text('First change', findRichText: true), findsOneWidget);
    expect(find.text('No release notes were published.'), findsOneWidget);
    expect(find.text('Added', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Oldest first'));
    await tester.pumpAndSettle();
    expect(top('v1.0'), lessThan(top('v1.1')));
    expect(top('v1.1'), lessThan(top('v2.0')));

    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();
    expect(top('v2.0'), lessThan(top('v1.1')));
    expect(top('v1.1'), lessThan(top('v1.0')));
    expect(find.byTooltip('Oldest first'), findsOneWidget);
  });

  testWidgets('loads the newest date once across sorting and reopening', (
    WidgetTester tester,
  ) async {
    final Completer<http.Response> response = Completer<http.Response>();
    final List<Uri> requests = <Uri>[];
    await http.runWithClient(
      () async {
        await openChangelog(tester);
        expect(find.text('Added', findRichText: true), findsOneWidget);
        expect(find.text('Sep 1, 2026'), findsNWidgets(2));
        expect(find.text('Oct 1, 2026'), findsNothing);
        expect(find.text('Unreleased'), findsNothing);
        expect(requests, hasLength(1));
        await tester.tap(find.byTooltip('Oldest first'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Newest first'));
        await tester.pumpAndSettle();
        expect(requests, hasLength(1));
        response.complete(
          http.Response(
            '{"tag_name":"v2.0","draft":false,'
            '"published_at":"2026-10-03T12:00:00Z"}',
            200,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Oct 3, 2026'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await openChangelog(tester);
        expect(find.text('Oct 3, 2026'), findsOneWidget);
        expect(
          requests.single.path,
          '/repos/Livinglist/Hacki/releases/tags/v2.0',
        );
      },
      () => MockClient((http.Request request) {
        requests.add(request.url);
        return response.future;
      }),
    );
  });
}

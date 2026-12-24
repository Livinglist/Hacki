import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/models/changelog_entry.dart';
import 'package:hacki/screens/changelog/changelog_screen.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('shows dates, Markdown and empty notes in publication order', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultAssetBundle(
          bundle: _ChangelogBundle(),
          child: const ChangelogScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double top(String tag) => tester.getTopLeft(find.text(tag)).dy;
    expect(top('v1.0'), lessThan(top('v1.1')));
    expect(top('v1.1'), lessThan(top('v2.0')));
    expect(find.text('Sep 1, 2026'), findsNWidgets(2));
    expect(find.text('First change', findRichText: true), findsOneWidget);
    expect(find.text('No release notes were published.'), findsOneWidget);
    expect(find.text('Added', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Newest first'));
    await tester.pumpAndSettle();
    expect(top('v2.0'), lessThan(top('v1.1')));
    expect(top('v1.1'), lessThan(top('v1.0')));
    expect(find.byTooltip('Oldest first'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:hacki/screens/item/widgets/thread_footer.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const String cat = 'ฅ^•ﻌ•^ฅ';

  Future<void> pumpFooter(WidgetTester tester, String tip) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ThreadFooter(tip: tip, isEyeCandyEnabled: true)),
      ),
    );
  }

  testWidgets('the cat tip pairs a long-pressable face with the hint', (
    WidgetTester tester,
  ) async {
    final List<String> tips = List<String>.generate(
      Constants.tipCount,
      Constants.tipAt,
    );
    final String hint = tips.singleWhere(
      (String tip) => tip == 'Long press to see the cutest cat in the world',
    );
    await pumpFooter(tester, hint);
    expect(find.text(hint), findsOneWidget);
    expect(find.text(cat), findsOneWidget);

    await tester.tap(find.text(cat));
    await tester.longPress(find.text(hint));
    await tester.pumpAndSettle();
    expect(find.byType(CatGalleryScreen), findsNothing);

    await tester.longPress(find.text(cat));
    await tester.pumpAndSettle();
    expect(find.byType(CatGalleryScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(cat), findsOneWidget);
  });

  testWidgets('thread tips explain Time Machine and slide actions', (
    WidgetTester tester,
  ) async {
    final List<String> tips = List<String>.generate(
      Constants.tipCount,
      Constants.tipAt,
    );
    for (final String tip in const <String>[
      'Tap a comment in Time Machine to jump to it in the thread',
      'Customize slide actions in Settings → Thread',
    ]) {
      expect(tips, contains(tip));
      await pumpFooter(tester, tip);
      expect(find.text(tip), findsOneWidget);
      expect(find.text(cat), findsNothing);
      expect(find.text(Constants.catGalleryTip), findsNothing);
    }
  });
}

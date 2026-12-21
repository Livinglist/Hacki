import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'the centered tribute follows the grid and scrolls on a small phone',
    (WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: CatGalleryScreen()));

      final Finder name = find.text('Taro');
      final Finder dates = find.text('October 2020 – November 2026');
      expect(
        tester.getTopLeft(name).dy,
        greaterThan(tester.getBottomLeft(find.byType(GridView)).dy),
      );
      expect(tester.getCenter(name).dx, tester.getCenter(dates).dx);
      final Finder closing = find.textContaining('We miss you, Taro.');
      for (final Finder line in <Finder>[
        dates,
        find.textContaining('She loved sleeping on our backpacks.'),
        find.textContaining('These are the little moments'),
        closing,
      ]) {
        expect(tester.widget<Text>(line).textAlign, TextAlign.center);
        expect(tester.getCenter(line).dx, 160);
      }
      await tester.drag(find.byType(GridView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(closing.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'the video, caption and tribute follow the grid on a small phone',
    (WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: CatGalleryScreen()));

      final Finder photos = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Image),
      );
      final Finder preview = find.byType(AspectRatio);
      final Finder recorded = find.text('February 11, 2022');
      final Finder caption = find.text(
        'Taro kept me company while I worked on Hacki.',
      );
      final Finder name = find.text('Taro');
      final Finder dates = find.text('October 2020 – November 2026');
      for (final Finder line in <Finder>[recorded, caption]) {
        expect(tester.widget<Text>(line).textAlign, TextAlign.center);
        expect(tester.getCenter(line).dx, tester.getCenter(preview).dx);
      }
      expect(
        tester.getTopLeft(recorded).dy,
        greaterThan(tester.getBottomLeft(preview).dy),
      );
      expect(
        tester.getTopLeft(caption).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(recorded).dy),
      );
      expect(
        tester.getTopLeft(name).dy,
        greaterThan(tester.getBottomLeft(caption).dy),
      );
      expect(tester.getCenter(name).dx, tester.getCenter(dates).dx);
      final Finder memory = find.text(
        'Our backpacks were your favorite place to nap. Now, every time '
        'we set one down, we wish you were here to curl up on it again.',
      );
      final Finder thanks = find.text(
        'Thank you for teaching us what unconditional love feels like.',
      );
      final Finder closing = find.text('We miss you, Taro.');
      double previousBottom = tester.getBottomLeft(name).dy;
      for (final Finder line in <Finder>[dates, memory, thanks, closing]) {
        expect(tester.widget<Text>(line).textAlign, TextAlign.center);
        expect(tester.getCenter(line).dx, 160);
        expect(tester.getTopLeft(line).dy, greaterThan(previousBottom));
        previousBottom = tester.getBottomLeft(line).dy;
      }
      await tester.drag(photos.first, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(photos.last.hitTestable(), findsOneWidget);
      await tester.ensureVisible(preview);
      await tester.pumpAndSettle();
      expect(preview.hitTestable(), findsOneWidget);
      expect(
        find.bySemanticsLabel('Play video of Taro beside a laptop'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        final ByteData video = await rootBundle.load(Constants.galleryVideo);
        expect(video.lengthInBytes, isPositive);
      });
      await tester.ensureVisible(closing);
      await tester.pumpAndSettle();
      expect(closing.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

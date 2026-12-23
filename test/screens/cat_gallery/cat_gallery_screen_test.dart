import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the gallery ends with Taro’s name and dates on a small phone', (
    WidgetTester tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: CatGalleryScreen()));

    expect(find.widgetWithText(AppBar, 'In memory of Taro'), findsOneWidget);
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
    expect(
      tester.widget<Text>(dates).style!.fontSize,
      greaterThan(tester.widget<Text>(recorded).style!.fontSize!),
    );
    for (final Finder line in <Finder>[recorded, caption, dates]) {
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
    expect(
      tester.getTopLeft(dates).dy,
      greaterThan(tester.getBottomLeft(name).dy),
    );
    final Finder galleryText = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(galleryText.last), tester.widget<Text>(dates));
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
    await tester.ensureVisible(dates);
    await tester.pumpAndSettle();
    expect(dates.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

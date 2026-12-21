import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/settings/cat_gallery_screen.dart';
import 'package:hacki/screens/settings/widgets/about_hacki_list_tile.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int taps;
  late int toggles;

  Future<void> pumpAbout(
    WidgetTester tester,
    String subtitle, {
    List<String> photos = const <String>[
      Constants.hackiIconPath,
      Constants.hackerNewsLogoPath,
      Constants.commentTileLeftSlidePath,
      Constants.commentTileRightSlidePath,
    ],
  }) async {
    taps = 0;
    toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AboutHackiListTile(
            subtitle: subtitle,
            photos: Future<List<String>>.value(photos),
            onTap: () => taps++,
            onToggleDevMode: () => toggles++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an empty gallery never advertises a long press', (
    WidgetTester tester,
  ) async {
    await pumpAbout(tester, Constants.catGalleryHint, photos: const <String>[]);
    expect(find.text(Constants.catGalleryHint), findsNothing);
    await tester.longPress(find.text('About'));
    await tester.pumpAndSettle();
    expect(toggles, 1);
    expect(find.byType(CatGalleryScreen), findsNothing);
  });

  testWidgets('other About phrases keep the developer mode shortcut', (
    WidgetTester tester,
  ) async {
    await pumpAbout(tester, 'Seek The Light');
    await tester.longPress(find.text('About'));
    await tester.pumpAndSettle();

    expect(toggles, 1);
    expect(taps, 0);
    expect(find.byType(CatGalleryScreen), findsNothing);
  });

  testWidgets('only a long press on the cat hint opens the 4x4 gallery', (
    WidgetTester tester,
  ) async {
    await pumpAbout(tester, Constants.catGalleryHint);
    expect(
      find.text('long press to see the cutest cat in the world'),
      findsOneWidget,
    );

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.byType(CatGalleryScreen), findsNothing);

    await tester.longPress(find.text(Constants.catGalleryHint));
    await tester.pumpAndSettle();
    expect(toggles, 0);
    expect(taps, 1);
    expect(find.byType(CatGalleryScreen), findsOneWidget);

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final Size size in const <Size>[Size(390, 844), Size(844, 390)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final Finder photos = find.byType(Image);
      expect(photos, findsNWidgets(16));
      final List<Offset> centers = List<Offset>.generate(
        16,
        (int i) => tester.getCenter(photos.at(i)),
      );
      expect(centers.map((Offset p) => p.dx).toSet(), hasLength(4));
      expect(centers.map((Offset p) => p.dy).toSet(), hasLength(4));
      expect(centers.every(size.contains), isTrue);
      final List<ImageProvider> images = tester
          .widgetList<Image>(photos)
          .map((Image image) => image.image)
          .toList();
      for (int i = 0; i < 4; i++) {
        expect(images.skip(i * 4).take(4).toSet(), hasLength(4));
        expect(<ImageProvider>{
          for (int row = 0; row < 4; row++) images[row * 4 + i],
        }, hasLength(4));
      }
    }

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(Constants.catGalleryHint), findsOneWidget);
    expect(toggles, 0);
  });
}

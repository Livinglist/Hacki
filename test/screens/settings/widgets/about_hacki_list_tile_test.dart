import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/screens/cat_gallery/cat_gallery_screen.dart';
import 'package:hacki/screens/settings/widgets/about_hacki_list_tile.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int taps;
  late int toggles;

  Future<void> pumpAbout(WidgetTester tester, String subtitle) async {
    taps = 0;
    toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AboutHackiListTile(
            subtitle: subtitle,
            onTap: () => taps++,
            onToggleDevMode: () => toggles++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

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

  testWidgets('only a long press on the cat hint opens the gallery', (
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
      final Finder photos = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Image),
      );
      expect(photos, findsNWidgets(12));
      final List<Offset> centers = List<Offset>.generate(
        12,
        (int i) => tester.getCenter(photos.at(i)),
      );
      expect(centers.map((Offset p) => p.dx).toSet(), hasLength(2));
      expect(centers.map((Offset p) => p.dy).toSet(), hasLength(6));
      expect(centers.take(4).every(size.contains), isTrue);

      final Finder poster = find.descendant(
        of: find.byType(AspectRatio),
        matching: find.byType(Image),
      );
      final Rect preview = tester.getRect(poster);
      final Rect lastPhoto = tester.getRect(photos.last);
      expect(preview.left, tester.getRect(photos.first).left);
      expect(preview.right, lastPhoto.right);
      expect(preview.top, lastPhoto.bottom + 4);
      expect(preview.height, closeTo(preview.width * 9 / 16, 0.01));

      final Set<ImageProvider> images = tester
          .widgetList<Image>(find.byType(Image))
          .map((Image image) => image.image)
          .toSet();
      expect(images, hasLength(13));
      await tester.runAsync(() async {
        for (final ImageProvider image in images) {
          await precacheImage(
            image,
            tester.element(find.byType(CatGalleryScreen)),
            onError: (Object error, StackTrace? stack) => fail('$error'),
          );
        }
      });
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<RawImage>(find.byType(RawImage))
            .every((RawImage image) => image.image != null),
        isTrue,
      );
    }

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(Constants.catGalleryHint), findsOneWidget);
    expect(toggles, 0);
  });
}

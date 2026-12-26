import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';

import '../../mocks/mocks.dart';

void main() {
  const String previewUrl = 'https://example.com/preview.jpg';
  const String description = 'Story description';
  final Finder logo = find.image(
    const AssetImage(Constants.hackerNewsLogoPath),
  );

  setUp(() => locator.registerSingleton<Logger>(MockLogger()));

  tearDown(() async {
    WebAnalyzer.cacheMap.clear();
    await locator.reset();
  });

  for (final bool expanded in <bool>[false, true]) {
    group(expanded ? 'Expanded preview' : 'Standard preview', () {
      Future<void> pumpPreview(
        WidgetTester tester, {
        String? url,
        bool showImage = true,
      }) async {
        final Story story = Story.fromJson(<String, dynamic>{
          'id': 42,
          'title': 'Story',
          if (url != null) 'url': url,
        });
        WebAnalyzer.cacheMap[WebAnalyzer.getKey(story)] = WebInfo(
          description: description,
          image: previewUrl,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LinkPreview(
                link: story.url,
                story: story,
                onTap: () {},
                shouldShowMetadata: true,
                shouldShowUrl: true,
                isOfflineReading: false,
                hasRead: false,
                isExpandedTileEnabled: expanded,
                isImageLeftAligned: false,
                shouldShowMultimedia: showImage,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(description), findsOneWidget);
      }

      for (final String? url in <String?>[
        null,
        'https://news.ycombinator.com/item?id=1',
        'news.ycombinator.com',
      ]) {
        testWidgets('uses the local logo for ${url ?? 'a missing URL'}', (
          WidgetTester tester,
        ) async {
          await pumpPreview(tester, url: url);
          expect(logo, findsOneWidget);
          expect(tester.widget<Image>(logo).fit, BoxFit.fitWidth);
          expect(find.byType(CachedNetworkImage), findsNothing);
        });
      }

      testWidgets('keeps external preview images on similar hosts', (
        WidgetTester tester,
      ) async {
        await pumpPreview(
          tester,
          url: 'https://news.ycombinator.com.example.org',
        );
        expect(logo, findsNothing);
        final CachedNetworkImage image = tester.widget(
          find.byType(CachedNetworkImage),
        );
        expect(image.imageUrl, previewUrl);
      });

      testWidgets('hides the logo when images are disabled', (
        WidgetTester tester,
      ) async {
        await pumpPreview(tester, showImage: false);
        expect(logo, findsNothing);
        expect(find.byType(CachedNetworkImage), findsNothing);
      });
    });
  }
}

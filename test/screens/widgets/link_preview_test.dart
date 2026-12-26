import 'package:bloc_test/bloc_test.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shimmer/shimmer.dart';

import '../../mocks/mocks.dart';

class _MockStoriesBloc extends MockBloc<StoriesEvent, StoriesState>
    implements StoriesBloc {}

void main() {
  const String previewUrl = 'https://example.com/preview.jpg';
  const String description = 'Story description';
  final Finder logo = find.image(
    const AssetImage(Constants.hackerNewsLogoPath),
  );
  final ValueVariant<Size> viewport = ValueVariant<Size>(<Size>{
    const Size(393, 852),
    const Size(800, 600),
  });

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
        bool imageOnLeft = false,
        bool settle = true,
      }) async {
        final StoriesBloc stories = _MockStoriesBloc();
        when(() => stories.state).thenReturn(const StoriesState.init());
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
              body: BlocProvider<StoriesBloc>.value(
                value: stories,
                child: StoryTile(
                  story: story,
                  onTap: () {},
                  shouldShowWebPreview: true,
                  shouldShowPreviewImage: showImage,
                  shouldShowMetadata: false,
                  shouldShowFavicon: false,
                  shouldShowUrl: true,
                  isExpandedTileEnabled: expanded,
                  isImageLeftAligned: imageOnLeft,
                ),
              ),
            ),
          ),
        );
        if (settle) {
          await tester.pumpAndSettle();
          expect(find.text(description), findsOneWidget);
        }
      }

      for (final bool left in <bool>[false, true]) {
        testWidgets('aligns the shimmer with the ${left ? 'left' : 'right'} '
            'image background', (WidgetTester tester) async {
          await tester.binding.setSurfaceSize(viewport.currentValue);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await pumpPreview(tester, imageOnLeft: left, settle: false);
          final Finder placeholders = find.descendant(
            of: find.byType(Shimmer),
            matching: find.byType(ColoredBox),
          );
          final Rect loading = tester.getRect(
            left ? placeholders.first : placeholders.last,
          );
          final Rect line = tester.getRect(
            left ? placeholders.at(1) : placeholders.first,
          );
          final Finder background = find
              .ancestor(of: logo, matching: find.byType(ColoredBox))
              .first;

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(tester.getRect(background), loading);
          await tester.pumpAndSettle();
          expect(tester.getRect(background), loading);
          final Rect text = tester.getRect(find.text(description));
          expect(line.left, text.left);
          expect(line.right, text.right);
        }, variant: viewport);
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

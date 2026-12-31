import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/item/widgets/widgets.dart';
import 'package:hacki/services/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPinCubit extends MockCubit<PinState> implements PinCubit {}

class _MockFavCubit extends MockCubit<FavState> implements FavCubit {}

class _MockTipsCubit extends MockCubit<TipsState> implements TipsCubit {}

class _Service implements TranslationService {
  bool available = true;
  final Completer<String> response = Completer<String>();

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> translate({
    required int commentId,
    required String text,
    required String targetLanguage,
  }) => response.future;
}

void main() {
  Future<void> pumpAction(WidgetTester tester, TranslationCubit cubit) async {
    await tester.pumpWidget(
      BlocProvider<TranslationCubit>.value(
        value: cubit,
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const <Widget>[TranslationIconButton()]),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('a thread without a translation provider hides the action', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: TranslationIconButton()));
    expect(find.byIcon(Icons.translate), findsNothing);
  });

  testWidgets('Off hides the action; the configured target shows it', (
    WidgetTester tester,
  ) async {
    final TranslationCubit cubit = TranslationCubit(service: _Service());
    addTearDown(cubit.close);
    await cubit.initialize();
    await pumpAction(tester, cubit);
    expect(find.byIcon(Icons.translate), findsNothing);
    cubit.setTargetLanguage('fr');
    // Bloc's asynchronous stream schedules the rebuild after the first frame.
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('Hide translation'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide translation'));
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('Show translation'), findsOneWidget);
    expect(cubit.state.targetLanguage, 'fr');
    cubit.setTargetLanguage('');
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.translate), findsNothing);
  });

  testWidgets('hide remains available while native translation is pending', (
    WidgetTester tester,
  ) async {
    final _Service service = _Service();
    final TranslationCubit cubit = TranslationCubit(service: service);
    addTearDown(cubit.close);
    await cubit.initialize(targetLanguage: 'fr');
    await pumpAction(tester, cubit);
    final Future<void> request = cubit.translate(commentId: 1, source: 'Hello');
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byTooltip('Hide translation'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(cubit.state.enabled, isFalse);
    service.response.complete('Bonjour');
    await request;
    expect(cubit.state.translationFor(commentId: 1, source: 'Hello'), isNull);
  });

  testWidgets('unavailable native translation keeps a disabled explanation', (
    WidgetTester tester,
  ) async {
    final _Service service = _Service()..available = false;
    final TranslationCubit cubit = TranslationCubit(service: service);
    addTearDown(cubit.close);
    await cubit.initialize(targetLanguage: 'fr');
    await pumpAction(tester, cubit);
    final IconButton button = tester.widget<IconButton>(
      find.byType(IconButton),
    );
    expect(button.onPressed, isNull);
    expect(button.tooltip, 'Translation is not available on this device.');
  });

  for (final (double, bool) layout in <(double, bool)>[
    (320, false),
    (345, true),
    (600, false),
    (800, true),
  ]) {
    final double width = layout.$1;
    final bool tablet = layout.$2;
    testWidgets(
      'translation remains visible and secondary actions stay reachable '
      'in a ${width.toInt()}px ${tablet ? 'tablet pane' : 'phone'} app bar',
      (WidgetTester tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final TranslationCubit cubit = TranslationCubit(service: _Service());
        addTearDown(cubit.close);
        await cubit.initialize(targetLanguage: 'fr');
        final _MockPinCubit pinCubit = _MockPinCubit();
        when(() => pinCubit.state).thenReturn(PinState.init());
        final _MockFavCubit favCubit = _MockFavCubit();
        when(() => favCubit.state).thenReturn(FavState.init());
        final _MockTipsCubit tipsCubit = _MockTipsCubit();
        when(
          () => tipsCubit.state,
        ).thenReturn(const TipsState(completedTips: <Tips>{Tips.itemScreen}));
        final Story story = Story.fromJson(const <String, dynamic>{
          'id': 123,
          'title': 'Native translation',
        });
        final GlobalKey fontSizeKey = GlobalKey();
        final bool expanded = tablet && width >= 600;
        int zoomTaps = 0;
        int fontSizeTaps = 0;
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: <BlocProvider<dynamic>>[
              BlocProvider<TranslationCubit>.value(value: cubit),
              BlocProvider<PinCubit>.value(value: pinCubit),
              BlocProvider<FavCubit>.value(value: favCubit),
              BlocProvider<TipsCubit>.value(value: tipsCubit),
            ],
            child: FeatureDiscovery(
              child: MaterialApp(
                home: Builder(
                  builder: (BuildContext context) => Scaffold(
                    appBar: CustomAppBar(
                      context: context,
                      item: story,
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      onFontSizeTap: () => fontSizeTaps++,
                      fontSizeIconButtonKey: fontSizeKey,
                      splitViewEnabled: tablet,
                      expanded: expanded,
                      onZoomTap: () => zoomTaps++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final Finder translation = find.byTooltip('Hide translation');
        expect(translation.hitTestable(), findsOneWidget);
        final Rect translationBounds = tester.getRect(translation);
        expect(translationBounds.left, greaterThanOrEqualTo(kToolbarHeight));
        expect(translationBounds.right, lessThanOrEqualTo(width));
        final Finder zoom = find.byIcon(
          expanded ? FeatherIcons.minimize2 : FeatherIcons.maximize2,
        );
        void expectZoomPosition() {
          if (tablet) {
            expect(zoom.hitTestable(), findsOneWidget);
            expect(
              tester.getCenter(zoom).dx,
              closeTo(kToolbarHeight / 2, 0.01),
            );
          } else {
            expect(zoom, findsNothing);
          }
        }

        expectZoomPosition();
        final Finder horizontalStrip = find.byWidgetPredicate(
          (Widget widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.horizontal,
        );
        expect(horizontalStrip, findsOneWidget);
        final Finder settings = find.byTooltip('Go to settings');
        if (width >= 600) {
          // Preserve the Material app bar's standard four-pixel end inset.
          expect(
            tester.getRect(settings).right,
            closeTo(tester.getRect(find.byType(CustomAppBar)).right - 4, 0.01),
          );
        }
        await tester.drag(horizontalStrip, const Offset(-250, 0));
        await tester.pumpAndSettle();
        expect(settings.hitTestable(), findsOneWidget);
        expect(
          find.byTooltip('Add to favorites').hitTestable(),
          findsOneWidget,
        );
        expect(
          find.byTooltip('Pin to home screen').hitTestable(),
          findsOneWidget,
        );
        expect(tester.getRect(translation), translationBounds);
        expect(translation.hitTestable(), findsOneWidget);
        expectZoomPosition();
        if (tablet) {
          await tester.tap(zoom);
          expect(zoomTaps, 1);
        }
        expect(tester.takeException(), isNull);

        await tester.drag(horizontalStrip, const Offset(250, 0));
        await tester.pumpAndSettle();
        expect(
          find.byTooltip('Search in thread').hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byKey(fontSizeKey));
        await tester.pumpAndSettle();
        expect(fontSizeTaps, 1);
        await tester.tap(translation);
        await tester.pumpAndSettle();
        expect(cubit.state.enabled, isFalse);
        expect(
          find.byTooltip('Show translation').hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        cubit.setTargetLanguage('');
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.translate), findsNothing);
        expectZoomPosition();
        if (width >= 600) {
          expect(
            tester.getRect(settings).right,
            closeTo(tester.getRect(find.byType(CustomAppBar)).right - 4, 0.01),
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}

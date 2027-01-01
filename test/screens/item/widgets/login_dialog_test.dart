import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/models/status.dart';
import 'package:hacki/screens/item/widgets/login_dialog.dart';
import 'package:hacki/utils/haptic_feedback_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../golden_test_utils.dart';

void main() {
  final Finder nativeLogin = find.widgetWithText(ElevatedButton, 'Log in');
  final Finder webLogin = find.widgetWithText(
    ElevatedButton,
    'Log in on Hacker News',
  );
  final Finder separator = find.text('or');

  setUpAll(() => registerFallbackValue(AuthInitialize()));

  Future<MockAuthBloc> pumpDialog(
    WidgetTester tester, {
    AuthState state = const AuthState.init(),
    String? reauthenticate,
  }) async {
    final MockAuthBloc auth = MockAuthBloc();
    when(() => auth.state).thenReturn(state);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: const MaterialApp(home: Scaffold()),
      ),
    );
    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        barrierDismissible: false,
        builder: (_) => LoginDialog(reauthenticate: reauthenticate),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return auth;
  }

  testWidgets('separates the login buttons with a centered choice', (
    WidgetTester tester,
  ) async {
    await pumpDialog(
      tester,
      state: const AuthState.init().copyWith(agreedToEULA: true),
    );
    final Offset cancel = tester.getCenter(find.text('Cancel'));
    final Offset login = tester.getCenter(find.text('Log in'));
    final Offset label = tester.getCenter(separator);
    final Finder lines = find.byType(Divider);
    expect(cancel.dx, lessThan(login.dx));
    expect(cancel.dy, login.dy);
    expect(login.dy, lessThan(label.dy));
    expect(lines, findsNWidgets(2));
    expect(tester.getCenter(lines.first).dy, label.dy);
    expect(tester.getCenter(lines.last).dy, label.dy);
    expect(tester.getTopRight(lines.first).dx, lessThan(label.dx));
    expect(tester.getTopLeft(lines.last).dx, greaterThan(label.dx));
    expect(label.dx, tester.getCenter(webLogin).dx);
    expect(label.dy, lessThan(tester.getCenter(webLogin).dy));
    final ElevatedButton native = tester.widget<ElevatedButton>(nativeLogin);
    final ElevatedButton web = tester.widget<ElevatedButton>(webLogin);
    expect(native.enabled, isTrue);
    expect(web.enabled, isTrue);
    expect(web.style, native.style);
  });

  for (final String label in <String>['Log in', 'Log in on Hacker News']) {
    testWidgets('$label shakes the unchecked agreement and gives feedback', (
      WidgetTester tester,
    ) async {
      final MockAuthBloc auth = await pumpDialog(tester);
      await tester.enterText(find.byType(TextField).first, 'alice');
      await tester.enterText(find.byType(TextField).last, 'pw');
      await tester.pumpAndSettle();

      final Finder checkbox = find.byIcon(Icons.check_box_outline_blank);
      final Finder agreement = find.text('End User Agreement');
      final Offset boxOrigin = tester.getCenter(checkbox);
      final Offset linkOrigin = tester.getCenter(agreement);
      final ModalRoute<dynamic>? dialog = ModalRoute.of(
        tester.element(checkbox),
      );
      final bool wasEnabled = HapticFeedbackUtils.enabled;
      addTearDown(() => HapticFeedbackUtils.enabled = wasEnabled);
      final List<Object?> haptics = <Object?>[];
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        },
      );

      for (final bool enabled in <bool>[true, false]) {
        HapticFeedbackUtils.enabled = enabled;
        haptics.clear();
        await tester.tap(find.widgetWithText(ElevatedButton, label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 35));

        final Offset movement = tester.getCenter(checkbox) - boxOrigin;
        expect(movement.dx.abs(), greaterThan(0.1));
        expect(movement.dy, closeTo(0, 0.01));
        expect(
          tester.getCenter(agreement) - linkOrigin,
          offsetMoreOrLessEquals(movement),
        );
        await tester.pump(const Duration(milliseconds: 65));
        final double nextDx = tester.getCenter(checkbox).dx - boxOrigin.dx;
        expect(nextDx.sign, -movement.dx.sign);
        expect(find.byType(SnackBar), findsNothing);

        await tester.pumpAndSettle();
        expect(tester.getCenter(checkbox), offsetMoreOrLessEquals(boxOrigin));
        expect(tester.getCenter(agreement), offsetMoreOrLessEquals(linkOrigin));
        expect(haptics, <String>[
          if (enabled) 'HapticFeedbackType.errorNotification',
        ]);
        expect(find.byType(SnackBar), findsNothing);
        expect(dialog?.isCurrent, isTrue);
        verifyNever(() => auth.add(any()));
      }

      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      verify(() => auth.add(AuthToggleAgreeToEULA())).called(1);
    });
  }

  testWidgets('native login proceeds after accepting the agreement', (
    WidgetTester tester,
  ) async {
    final MockAuthBloc auth = await pumpDialog(
      tester,
      state: const AuthState.init().copyWith(agreedToEULA: true),
    );
    await tester.enterText(find.byType(TextField).first, 'alice');
    await tester.enterText(find.byType(TextField).last, 'pw');
    await tester.tap(nativeLogin);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    verify(
      () => auth.add(AuthLogin(username: 'alice', password: 'pw')),
    ).called(1);
  });

  testWidgets('reauthentication offers web login only', (
    WidgetTester tester,
  ) async {
    await pumpDialog(
      tester,
      state: const AuthState.init().copyWith(isLoggedIn: true),
      reauthenticate: 'alice',
    );
    expect(
      find.text(
        'Log in again as alice, then retry your action. ${Constants.sadFace}',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(nativeLogin, findsNothing);
    expect(separator, findsNothing);
    expect(tester.widget<ElevatedButton>(webLogin).enabled, isTrue);
  });

  testWidgets('loading hides the login choices', (WidgetTester tester) async {
    await pumpDialog(
      tester,
      state: const AuthState.init().copyWith(status: Status.inProgress),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(separator, findsNothing);
    expect(webLogin, findsNothing);
  });
}

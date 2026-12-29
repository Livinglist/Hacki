import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/models/status.dart';
import 'package:hacki/screens/item/widgets/login_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../golden_test_utils.dart';

/// Checks which login choices are available before and after signing in.
void main() {
  // Both login choices should share a button style across the divider.
  final Finder nativeLogin = find.widgetWithText(ElevatedButton, 'Log in');
  final Finder webLogin = find.widgetWithText(
    ElevatedButton,
    'Log in on Hacker News',
  );
  final Finder separator = find.text('or');

  // Present a real modal so the test can check reminders above its barrier.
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
    testWidgets('$label reminds the user to accept the agreement', (
      WidgetTester tester,
    ) async {
      final MockAuthBloc auth = await pumpDialog(tester);
      await tester.enterText(find.byType(TextField).first, 'alice');
      await tester.enterText(find.byType(TextField).last, 'pw');
      await tester.tap(find.widgetWithText(ElevatedButton, label));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(LoginDialog),
          matching: find.text(
            'Please accept the End User Agreement to continue. '
            '${Constants.happyFace}',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsOneWidget);
      verifyNever(() => auth.add(AuthLogin(username: 'alice', password: 'pw')));

      await tester.tap(find.byIcon(Icons.check_box_outline_blank));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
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

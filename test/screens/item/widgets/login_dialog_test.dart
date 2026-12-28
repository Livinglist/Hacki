import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/models/status.dart';
import 'package:hacki/screens/item/widgets/login_dialog.dart';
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

  Future<void> pumpDialog(
    WidgetTester tester, {
    AuthState state = const AuthState.init(),
    String? reauthenticate,
  }) async {
    final MockAuthBloc auth = MockAuthBloc();
    when(() => auth.state).thenReturn(state);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp(home: LoginDialog(reauthenticate: reauthenticate)),
      ),
    );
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

  testWidgets('both login options require accepting the agreement', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);
    expect(tester.widget<ElevatedButton>(webLogin).enabled, isFalse);
    expect(tester.widget<ElevatedButton>(nativeLogin).enabled, isFalse);
  });

  testWidgets('reauthentication offers web login only', (
    WidgetTester tester,
  ) async {
    await pumpDialog(
      tester,
      state: const AuthState.init().copyWith(isLoggedIn: true),
      reauthenticate: 'alice',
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

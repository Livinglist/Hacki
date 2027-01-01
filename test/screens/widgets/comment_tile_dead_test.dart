import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

class _MockBlocklistCubit extends MockCubit<BlocklistState>
    implements BlocklistCubit {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

const String _written = 'What the author wrote before it was killed.';

/// The API withholds the text of a dead comment, the website does not.
Comment _deadComment({required String text}) => BuildableComment.fromComment(
  Comment.fromJson(<String, dynamic>{
    'id': 42,
    'parent': 1,
    'by': 'comment-author',
    'text': text,
    'dead': true,
    'type': 'comment',
  }),
  elements: LinkifierUtils.linkify(text),
);

void main() {
  late _MockPreferenceCubit preferences;
  late _MockBlocklistCubit blocklist;
  late _MockAuthBloc auth;

  setUp(() {
    L10n.reset();
    preferences = _MockPreferenceCubit();
    blocklist = _MockBlocklistCubit();
    when(() => blocklist.state).thenReturn(BlocklistState.init());
    auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(const AuthState.init());
  });

  tearDown(() async {
    await preferences.close();
    await blocklist.close();
    await auth.close();
    L10n.reset();
  });

  Future<void> pumpTile(
    WidgetTester tester, {
    required Comment comment,
    required bool showDead,
  }) async {
    when(() => preferences.state).thenReturn(
      PreferenceState.init().copyWithPreference(
        ShowDeadPreference(val: showDead),
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: <BlocProvider<dynamic>>[
          BlocProvider<PreferenceCubit>.value(value: preferences),
          BlocProvider<BlocklistCubit>.value(value: blocklist),
          BlocProvider<AuthBloc>.value(value: auth),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CommentTile(
                comment: comment,
                fetchMode: FetchMode.eager,
                isActionable: false,
                isCollapsable: false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final Finder written = find.textContaining(_written, findRichText: true);
  final Finder placeholder = find.text('dead');
  final Finder marker = find.text(' [dead]');

  testWidgets('conceals a dead comment by default', (
    WidgetTester tester,
  ) async {
    await pumpTile(
      tester,
      comment: _deadComment(text: _written),
      showDead: false,
    );

    expect(placeholder, findsWidgets);
    expect(written, findsNothing);
    expect(marker, findsNothing);
  });

  testWidgets('shows a dead comment, marked as dead, when asked to', (
    WidgetTester tester,
  ) async {
    await pumpTile(
      tester,
      comment: _deadComment(text: _written),
      showDead: true,
    );

    expect(written, findsWidgets);
    expect(marker, findsOneWidget);
    expect(placeholder, findsNothing);
    expect(
      find.ancestor(of: written, matching: find.byType(Opacity)),
      findsWidgets,
    );
  });

  testWidgets('keeps the placeholder when the text was withheld', (
    WidgetTester tester,
  ) async {
    await pumpTile(
      tester,
      comment: _deadComment(text: '[dead]'),
      showDead: true,
    );

    expect(placeholder, findsWidgets);
    expect(marker, findsNothing);
    expect(find.textContaining('[dead]', findRichText: true), findsNothing);
  });
}

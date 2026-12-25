import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/screens/widgets/item_text.dart';
import 'package:hacki/utils/linkifier_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceCubit extends MockCubit<PreferenceState>
    implements PreferenceCubit {}

void main() {
  const String url =
      'https://example.com/short-reads/2026/08/18/a-long-link-that-wraps/';

  Future<void> pumpComment(
    WidgetTester tester,
    String text, {
    required bool selectable,
    VoidCallback? onTap,
  }) async {
    final _MockPreferenceCubit preferences = _MockPreferenceCubit();
    when(() => preferences.state).thenReturn(PreferenceState.init());
    addTearDown(preferences.close);
    final Comment comment = Comment.fromJson(<String, dynamic>{'text': text});
    await tester.pumpWidget(
      BlocProvider<PreferenceCubit>.value(
        value: preferences,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: ItemText(
                item: selectable
                    ? BuildableComment.fromComment(
                        comment,
                        elements: LinkifierUtils.linkify(text),
                      )
                    : comment,
                textScaler: TextScaler.noScaling,
                selectable: selectable,
                onTap: onTap,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<TextBox> expectInlineLink(
    List<TextBox> Function(TextSelection) boxesForSelection,
    String text,
  ) {
    final TextBox label = boxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 1),
    ).first;
    final List<TextBox> link = boxesForSelection(
      TextSelection(baseOffset: text.indexOf(url), extentOffset: text.length),
    );
    expect(link.first.top, label.top);
    expect(link.last.top, greaterThan(label.top));
    return link;
  }

  testWidgets('a quoted URL wraps beside the marker and stays interactive', (
    WidgetTester tester,
  ) async {
    String? copied;
    String? opened;
    int taps = 0;
    const MethodChannel launcher = MethodChannel(
      'plugins.flutter.io/url_launcher',
    );
    tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<dynamic, dynamic>)['text'] as String;
        }
        return null;
      })
      ..setMockMethodCallHandler(launcher, (MethodCall call) async {
        if (call.method == 'canLaunch') {
          opened = (call.arguments as Map<dynamic, dynamic>)['url'] as String;
        }
        return false;
      });

    const String text = '> $url';
    await pumpComment(tester, text, selectable: true, onTap: () => taps++);
    final EditableTextState editable = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    expect(editable.widget.controller.text, text);
    final RenderEditable render = editable.renderEditable;
    final List<TextBox> boxes = expectInlineLink(
      render.getBoxesForSelection,
      text,
    );

    await tester.longPressAt(render.localToGlobal(boxes.last.toRect().center));
    await tester.pumpAndSettle();
    expect(copied, url);
    expect(opened, isNull);
    await tester.tapAt(render.localToGlobal(boxes.first.toRect().center));
    await tester.pumpAndSettle();
    expect(opened, url);
    expect(taps, 0);

    editable.widget.controller.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
    editable.copySelection(SelectionChangedCause.toolbar);
    await tester.pumpAndSettle();
    expect(copied, text);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('a non-selectable footnote wraps beside its label', (
    WidgetTester tester,
  ) async {
    const String text = '[1] $url';
    await pumpComment(tester, text, selectable: false);
    final RenderParagraph render = tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: find.byType(ItemText),
            matching: find.byType(RichText),
          )
          .first,
    );
    expect(render.text.toPlainText(), text);
    expectInlineLink(render.getBoxesForSelection, text);
  });
}

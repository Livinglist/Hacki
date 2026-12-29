import 'package:flutter_test/flutter_test.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:mocktail/mocktail.dart';

class _MockPostRepository extends Mock implements PostRepository {}

/// Checks that a rejected story stays editable until a retry succeeds.
void main() {
  test('keeps a rejected submission for retry until accepted', () async {
    final _MockPostRepository repository = _MockPostRepository();
    final SubmitCubit cubit = SubmitCubit(postRepository: repository)
      ..onTitleChanged('Ask HN')
      ..onTextChanged('Question');
    addTearDown(cubit.close);
    bool accepted = false;
    when(
      () => repository.submit(title: 'Ask HN', text: 'Question'),
    ).thenAnswer((_) async => accepted);

    await cubit.submit();

    expect(cubit.state.status, Status.failure);
    expect(cubit.state.title, 'Ask HN');
    expect(cubit.state.text, 'Question');

    accepted = true;
    await cubit.submit();
    expect(cubit.state.status, Status.success);
  });
}

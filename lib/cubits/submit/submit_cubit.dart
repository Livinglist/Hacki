import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/post_repository.dart';

part 'submit_state.dart';

class SubmitCubit extends Cubit<SubmitState> {
  SubmitCubit({PostRepository? postRepository})
    : _postRepository = postRepository ?? locator.get<PostRepository>(),
      super(const SubmitState.init());

  final PostRepository _postRepository;

  void onTitleChanged(String title) {
    emit(state.copyWith(title: title));
  }

  void onUrlChanged(String url) {
    emit(state.copyWith(url: url));
  }

  void onTextChanged(String text) {
    emit(state.copyWith(text: text));
  }

  Future<void> submit() async {
    final String? title = state.title;
    if (title == null || title.isEmpty) return;

    emit(state.copyWith(status: Status.inProgress));

    try {
      final bool successful = await _postRepository.submit(
        title: title,
        url: state.url,
        text: state.text,
      );
      if (isClosed) return;
      emit(
        state.copyWith(status: successful ? Status.success : Status.failure),
      );
    } on Exception {
      if (!isClosed) emit(state.copyWith(status: Status.failure));
    }
  }
}

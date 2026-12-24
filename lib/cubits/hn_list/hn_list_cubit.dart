import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';

part 'hn_list_state.dart';

class HnListCubit extends Cubit<HnListState> with Loggable {
  HnListCubit({required this.type, HackerNewsWebRepository? repository})
    : assert(!type.isStoryList, 'Use StoriesBloc for story lists.'),
      _repository = repository ?? locator.get<HackerNewsWebRepository>(),
      super(const HnListState());

  final StoryType type;
  final HackerNewsWebRepository _repository;

  Future<void> load({int page = 1}) async {
    if (state.status.isLoading) return;
    emit(state.withStatus(Status.inProgress, page: page));
    try {
      final HnListState result;
      if (type == StoryType.leaders || type == StoryType.topColors) {
        result = HnListState(
          entries: type == StoryType.leaders
              ? await _repository.fetchLeaders()
              : await _repository.fetchTopColors(),
          status: Status.success,
        );
      } else {
        final List<Comment> comments = await _repository.fetchListComments(
          type,
          page: page,
        );
        final Map<int, Comment> byId = <int, Comment>{
          if (page > 1)
            for (final Comment comment in state.comments) comment.id: comment,
          for (final Comment comment in comments) comment.id: comment,
        };
        result = HnListState(
          comments: byId.values.toList(),
          page: page,
          hasMore: _repository.hasNextPage(type),
          status: Status.success,
        );
      }
      if (!isClosed) emit(result);
    } on Exception catch (error, stackTrace) {
      logError('Error loading $type', error: error, stackTrace: stackTrace);
      if (!isClosed) emit(state.withStatus(Status.failure, page: page));
    }
  }

  @override
  String get logIdentifier => 'HnListCubit';
}

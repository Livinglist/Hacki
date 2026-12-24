part of 'stories_bloc.dart';

abstract class StoriesEvent extends Equatable {
  @override
  List<Object?> get props => <Object?>[];
}

class LoadStories extends StoriesEvent {
  LoadStories({required this.type});

  final StoryType type;

  @override
  List<Object?> get props => <Object?>[type];
}

class StoriesInitialize extends StoriesEvent {
  StoriesInitialize({this.startup = false});

  final bool startup;

  @override
  List<Object?> get props => <Object?>[];
}

class StoriesRefresh extends StoriesEvent {
  StoriesRefresh({required this.type});

  final StoryType type;

  @override
  List<Object?> get props => <Object?>[type];
}

class StoriesLoadMore extends StoriesEvent {
  StoriesLoadMore({required this.type, this.shouldUseApi = false});

  final StoryType type;

  final bool shouldUseApi;

  @override
  List<Object?> get props => <Object?>[type, shouldUseApi];
}

class StoriesDownload extends StoriesEvent {
  StoriesDownload({required this.includingWebPage});

  final bool includingWebPage;

  @override
  List<Object?> get props => <Object?>[includingWebPage];
}

class StoriesCancelDownload extends StoriesEvent {
  StoriesCancelDownload();

  @override
  List<Object?> get props => <Object?>[];
}

class StoryDownloaded extends StoriesEvent {
  StoryDownloaded({required this.skipped});

  final bool skipped;

  @override
  List<Object?> get props => <Object?>[skipped];
}

class StoriesExitOfflineMode extends StoriesEvent {
  @override
  List<Object?> get props => <Object?>[];
}

class StoriesEnterOfflineMode extends StoriesEvent {
  @override
  List<Object?> get props => <Object?>[];
}

class UpdateMaxOfflineStoriesCount extends StoriesEvent {
  UpdateMaxOfflineStoriesCount({required this.count});

  final MaxOfflineStoriesCount count;

  @override
  List<Object?> get props => <Object?>[count];
}

class ClearMaxOfflineStoriesCount extends StoriesEvent {
  ClearMaxOfflineStoriesCount();

  @override
  List<Object?> get props => <Object?>[];
}

class StoryLoaded extends StoriesEvent {
  StoryLoaded({required this.story, required this.type});

  final Story story;
  final StoryType type;

  @override
  List<Object?> get props => <Object?>[story, type];
}

enum StoryPageResult { success, exhausted, failure, retryWithApi }

class StoryLoadingCompleted extends StoryLoaded {
  StoryLoadingCompleted({required super.type, required this.result})
    : super(story: Story.empty());

  final StoryPageResult result;

  @override
  List<Object?> get props => <Object?>[type, result];
}

class StoryRead extends StoriesEvent {
  StoryRead({required this.story});

  final Story story;

  @override
  List<Object?> get props => <Object?>[story];
}

class StoryUnread extends StoriesEvent {
  StoryUnread({required this.story});

  final Story story;

  @override
  List<Object?> get props => <Object?>[story];
}

class ClearAllReadStories extends StoriesEvent {
  @override
  List<Object?> get props => <Object?>[];
}

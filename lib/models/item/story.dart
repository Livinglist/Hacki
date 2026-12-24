import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/item/item.dart';

class Story extends Item {
  const Story({
    required super.descendants,
    required super.id,
    required super.score,
    required super.time,
    required super.by,
    required super.title,
    required super.type,
    required super.url,
    required super.text,
    required super.kids,
    required super.parts,
    required super.hidden,
    super.dead = false,
    super.deleted = false,
  }) : super(parent: 0);

  Story.empty() : super.empty();

  Story.placeholder()
    : super(
        id: 0,
        score: 0,
        descendants: 0,
        time: 1171872000,
        by: 'Y Combinator',
        title: 'Hacker News Guidelines'.i18n,
        url: Constants.guidelineLink,
        kids: <int>[],
        dead: false,
        parts: <int>[],
        deleted: false,
        parent: 0,
        text: '',
        type: '',
        hidden: false,
      );

  Story.fromJson(super.json) : super.fromJson();

  Story copyWith({bool? hidden}) {
    return Story(
      descendants: descendants,
      id: id,
      score: score,
      time: time,
      by: by,
      title: title,
      type: type,
      url: url,
      text: text,
      kids: kids,
      parts: parts,
      dead: dead,
      deleted: deleted,
      hidden: hidden ?? this.hidden,
    );
  }

  String get metadata =>
      '{score, plural, one{1 pt} other{{score} pts}} / '
              '{comments, plural, one{1 cmt} other{{comments} '
              'cmts}} / {author} / {time}'
          .i18nWith(<String, Object>{
            'score': score,
            'comments': descendants,
            'author': by,
            'time': shortTimeAgo,
          });

  String get metadataWithShortTimeAgoString => metadata;

  String get screenReaderLabel =>
      '{title}, at {url}, by {author} {time}. This '
              'story has {score, plural, one{1 point} '
              'other{{score} points}} and {comments, plural, '
              'one{1 comment} other{{comments} comments}}.'
          .i18nWith(<String, Object>{
            'title': title,
            'url': readableUrl,
            'author': by,
            'time': timeAgo,
            'score': score,
            'comments': descendants,
          });

  String get simpleMetadata =>
      '{score, plural, one{1 point} other{{score} '
              'points}} {comments, plural, one{1 comment} '
              'other{{comments} comments}} {time}'
          .i18nWith(<String, Object>{
            'score': score,
            'comments': descendants,
            'time': timeAgo,
          });

  String get readableUrl {
    final Uri url = Uri.parse(this.url);
    final String authority = url.authority.replaceFirst('www.', '');
    return authority;
  }

  @override
  String toString() => 'Story $id';
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/models.dart';
import 'package:hacki/repositories/repositories.dart';
import 'package:hacki/utils/utils.dart';
import 'package:path_provider_android/path_provider_android.dart';
import 'package:path_provider_foundation/path_provider_foundation.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';
import 'package:workmanager/workmanager.dart';

void fetcherCallbackDispatcher() {
  Workmanager().executeTask((
    String task,
    Map<String, dynamic>? inputData,
  ) async {
    if (Platform.isAndroid) {
      PathProviderAndroid.registerWith();
      SharedPreferencesAndroid.registerWith();
    } else if (Platform.isIOS) {
      PathProviderFoundation.registerWith();
      SharedPreferencesFoundation.registerWith();
    }

    await Fetcher.fetchReplies();

    return Future<bool>.value(true);
  });
}

abstract class Fetcher {
  static const int _subscriptionUpperLimit = 15;

  static Future<void> fetchReplies() async {
    WidgetsFlutterBinding.ensureInitialized();
    final PreferenceRepository preferenceRepository = PreferenceRepository();
    L10n.languageCode = await preferenceRepository.initializeLanguagePreference(
      preferenceKey: const LanguagePreference().key,
    );

    // This runs in its own isolate, which does not share the proxy of the
    // app.
    ProxyHttpOverrides.install(await preferenceRepository.networkProxy);

    final AuthRepository authRepository = AuthRepository(
      preferenceRepository: preferenceRepository,
    );
    final SembastRepository sembastRepository = SembastRepository();
    final HackerNewsRepository hackerNewsRepository = HackerNewsRepository(
      sembastRepository: sembastRepository,
    );
    final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
        FlutterLocalNotificationsPlugin();

    final String? username = await authRepository.username;
    final List<int> unreadIds = await preferenceRepository.unreadCommentsIds;

    if (username == null || username.isEmpty) return;

    Comment? newReply;

    await hackerNewsRepository.fetchSubmitted(userId: username).then((
      List<int>? submittedItems,
    ) async {
      if (submittedItems != null) {
        final List<int> subscribedItems = submittedItems.sublist(
          0,
          min(_subscriptionUpperLimit, submittedItems.length),
        );

        for (final int id in subscribedItems) {
          await hackerNewsRepository.fetchRawItem(id: id).then((
            Item? item,
          ) async {
            final List<int> kids = item?.kids ?? <int>[];
            final List<int> previousKids =
                (await sembastRepository.kids(of: id)) ?? <int>[];

            await sembastRepository.updateKidsOf(id: id, kids: kids);

            final Set<int> diff = <int>{
              ...kids,
            }.difference(<int>{...previousKids});

            if (diff.isNotEmpty) {
              for (final int newCommentId in diff) {
                if (unreadIds.contains(newCommentId)) continue;

                await hackerNewsRepository
                    .fetchRawComment(id: newCommentId)
                    .then((Comment? comment) async {
                      if (comment != null &&
                          !comment.dead &&
                          !comment.deleted) {
                        final bool hasPushedBefore = await preferenceRepository
                            .hasPushed(comment.id);

                        await sembastRepository.saveComment(comment);
                        await sembastRepository.updateIdsOfCommentsRepliedToMe(
                          comment.id,
                        );

                        if (!hasPushedBefore) {
                          newReply = comment;
                        }
                      }
                    });

                if (newReply != null) break;
              }
            }
          });

          if (newReply != null) break;
        }
      }
    });

    // Push notification for new unread reply that has not been
    // pushed before.
    if (newReply != null) {
      final Story? story = await hackerNewsRepository.fetchRawParentStory(
        id: newReply!.id,
      );
      final String text = HtmlUtils.parseHtml(newReply!.text);

      if (story != null) {
        final Map<String, int> payloadJson = <String, int>{
          'commentId': newReply!.id,
          'storyId': story.id,
        };
        final String payload = jsonEncode(payloadJson);

        await preferenceRepository.updateHasPushed(newReply!.id);

        await flutterLocalNotificationsPlugin.show(
          id: newReply?.id ?? 0,
          title: 'You have a new reply! {face}'.i18nWith(<String, Object>{
            'face': Constants.happyFace,
          }),
          body: '${newReply?.by}: $text',
          notificationDetails: const NotificationDetails(
            iOS: DarwinNotificationDetails(
              presentBadge: false,
              threadIdentifier: 'hacki',
            ),
          ),
          payload: payload,
        );
      }
    }
  }
}

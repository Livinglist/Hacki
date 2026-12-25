import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/models/post_data.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:hacki/repositories/preference_repository.dart';
import 'package:hacki/utils/utils.dart';

/// [PostRepository] is for posting contents to Hacker News.
class PostRepository extends PostableRepository {
  PostRepository({
    super.dio,
    PreferenceRepository? storageRepository,
    RemoteConfigState Function()? remoteConfig,
  }) : _preferenceRepository =
           storageRepository ?? locator.get<PreferenceRepository>(),
       _remoteConfig = remoteConfig ?? RemoteConfigState.init;

  final PreferenceRepository _preferenceRepository;
  final RemoteConfigState Function() _remoteConfig;

  Map<String, String> _formValues(List<int>? data) {
    final RemoteConfigState config = _remoteConfig();
    return HtmlUtils.getHiddenFormValues(
      data,
      formSelector: config.formSelector,
      hiddenInputSelector: config.hiddenInputSelector,
    );
  }

  Future<bool> comment({required int parentId, required String text}) async {
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;
    final Uri uri = Uri.https(authority, 'comment');

    if (username == null || password == null) {
      return false;
    }

    final PostDataMixin data = CommentPostData(
      acct: username,
      pw: password,
      parent: parentId,
      text: text,
    );

    return performDefaultPost(
      uri,
      data,
      validateLocation: (String? location) => location == '/',
    );
  }

  Future<bool> submit({
    required String title,
    String? url,
    String? text,
  }) async {
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;

    if (username == null || password == null) {
      return false;
    }

    final Response<List<int>> formResponse = await getFormResponse(
      username: username,
      password: password,
      path: 'submitlink',
    );
    final Map<String, String> formValues = _formValues(formResponse.data);
    final String? fnid = formValues['fnid'];
    final String? fnop = formValues['fnop'];

    if (fnid == null || fnid.isEmpty || fnop == null || fnop.isEmpty) {
      return false;
    }

    final String? cookie = formResponse.headers.value(
      HttpHeaders.setCookieHeader,
    );

    final Uri uri = Uri.https(authority, 'r');
    final PostDataMixin data = SubmitPostData(
      fnid: fnid,
      fnop: fnop,
      title: title,
      url: url,
      text: text,
    );

    return performDefaultPost(
      uri,
      data,
      cookie: cookie,
      validateLocation: (String? location) => location == '/newest',
    );
  }

  Future<bool> edit({required int id, String? text}) async {
    final String? username = await _preferenceRepository.username;
    final String? password = await _preferenceRepository.password;

    if (username == null || password == null) {
      return false;
    }

    final Response<List<int>> formResponse = await getFormResponse(
      username: username,
      password: password,
      id: id,
      path: 'edit',
    );
    final String? hmac = _formValues(formResponse.data)['hmac'];

    if (hmac == null || hmac.isEmpty) {
      return false;
    }

    final String? cookie = formResponse.headers.value(
      HttpHeaders.setCookieHeader,
    );

    final Uri uri = Uri.https(authority, 'xedit');
    final PostDataMixin data = EditPostData(hmac: hmac, id: id, text: text);

    return performDefaultPost(uri, data, cookie: cookie);
  }
}

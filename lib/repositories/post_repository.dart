import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/post_data.dart';
import 'package:hacki/repositories/auth_repository.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:html/dom.dart' show Document, Element;
import 'package:html/parser.dart';

/// [PostRepository] uses the session from [AuthRepository] to post content
/// to Hacker News.
///
/// Use [comment] to reply to an item, [submit] to post a story, and [edit]
/// to update an existing item.
class PostRepository extends PostableRepository with Loggable {
  PostRepository({super.dio, AuthRepository? authRepository})
    : _authRepository = authRepository ?? locator.get<AuthRepository>();

  final AuthRepository _authRepository;

  Future<bool> comment({required int parentId, required String text}) {
    return _postForm(
      path: 'item',
      id: parentId,
      action: 'comment',
      data: (Element form) {
        final String? hmac = _hidden(form, 'hmac');
        if (hmac == null || _hidden(form, 'parent') != '$parentId') return null;
        return <String, dynamic>{
          'parent': parentId,
          'goto': 'item?id=$parentId',
          'hmac': hmac,
          'text': text,
        };
      },
      success: (Uri uri) =>
          uri.path == '/item' && uri.queryParameters['id'] == '$parentId',
    );
  }

  Future<bool> submit({required String title, String? url, String? text}) {
    return _postForm(
      path: 'submitlink',
      action: 'r',
      data: (Element form) {
        final String? fnid = _hidden(form, 'fnid');
        final String? fnop = _hidden(form, 'fnop');
        if (fnid == null || fnop == null) return null;
        return SubmitPostData(
          fnid: fnid,
          fnop: fnop,
          title: title,
          url: url,
          text: text,
        ).toJson();
      },
      success: (Uri uri) => uri.path == '/newest',
    );
  }

  Future<bool> edit({required int id, String? text}) {
    return _postForm(
      path: 'edit',
      id: id,
      action: 'xedit',
      data: (Element form) {
        final String? hmac = _hidden(form, 'hmac');
        if (hmac == null) return null;
        return EditPostData(hmac: hmac, id: id, text: text).toJson();
      },
      success: (Uri uri) => uri.path == '/item',
    );
  }

  static String? _hidden(Element form, String name) {
    final String? value = form
        .querySelector('input[type="hidden"][name="$name"]')
        ?.attributes['value'];
    return value == null || value.isEmpty ? null : value;
  }

  Future<bool> _postForm({
    required String path,
    required String action,
    required Map<String, dynamic>? Function(Element) data,
    required bool Function(Uri) success,
    int? id,
  }) async {
    try {
      final String? cookie = await _authRepository.sessionCookie();
      if (cookie == null) return false;

      final Options options = sessionOptions(cookie);
      final Uri page = Uri.https(
        authority,
        path,
        id == null ? null : <String, String>{'id': '$id'},
      );
      final Response<String> response = await dio.getUri<String>(
        page,
        options: options,
      );
      final Document document = parse(response.data ?? '');
      if (requiresLogin(response, document)) {
        await _authRepository.invalidateSession(cookie);
        return false;
      }
      if (response.statusCode != HttpStatus.ok) return false;

      // Only send the expected fields to the fixed Hacker News endpoint.
      final Element? form = document.querySelector(
        'form[action="$action"], form[action="/$action"]',
      );
      if (form == null) return false;
      final Map<String, dynamic>? fields = data(form);
      // A logout or account switch can happen while the form is loading.
      if (fields == null ||
          await _authRepository.savedSessionCookie() != cookie) {
        return false;
      }

      final Uri target = Uri.https(authority, action);
      final Response<String> result = await dio.postUri<String>(
        target,
        options: options.copyWith(
          contentType: Headers.formUrlEncodedContentType,
        ),
        data: fields,
      );
      if (requiresLogin(result, parse(result.data ?? ''))) {
        // Leave retries to the user. Replaying a POST after signing in
        // could duplicate a reply or reuse a token from the old session.
        await _authRepository.invalidateSession(cookie);
        return false;
      }

      final String? location = result.headers.value(HttpHeaders.locationHeader);
      if (result.statusCode != HttpStatus.found || location == null) {
        return false;
      }
      final Uri destination = target.resolve(location);
      return destination.isScheme('https') &&
          destination.authority == authority &&
          success(destination);
    } on Exception catch (error) {
      // A request error may include the cookie or the contents of the form.
      logError('failed to post $action: ${error.runtimeType}');
      return false;
    }
  }

  @override
  String get logIdentifier => 'PostRepository';
}

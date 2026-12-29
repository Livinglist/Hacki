import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:hacki/config/locator.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/post_data.dart';
import 'package:hacki/repositories/auth_repository.dart';
import 'package:hacki/repositories/postable_repository.dart';
import 'package:html/dom.dart' show Document, Element;

/// [PostRepository] uses the session from [AuthRepository] to post content
/// to Hacker News.
///
/// Use [comment] to reply to an item, [submit] to post a story, and [edit]
/// to update an existing item.
class PostRepository extends PostableRepository with Loggable {
  /// Uses the shared Hacker News session unless [authRepository] is supplied.
  PostRepository({super.dio, AuthRepository? authRepository})
    : _authRepository = authRepository ?? locator.get<AuthRepository>();

  /// The session provider for form reads, writes and sign-in recovery.
  final AuthRepository _authRepository;

  /// Posts [text] as a reply to the story or comment identified by [parentId].
  ///
  /// A successful redirect must return to that parent's discussion. The
  /// fragment can point to the new reply.
  Future<bool> comment({required int parentId, required String text}) {
    return _postForm(
      path: 'item',
      id: parentId,
      action: 'comment',
      data: (Element form) {
        // Use the form's token only for the parent named in that same form.
        final String? hmac = _hidden(form, 'hmac');
        if (hmac == null || _hidden(form, 'parent') != '$parentId') return null;
        return <String, dynamic>{
          'parent': parentId,
          'goto': 'item?id=$parentId',
          'hmac': hmac,
          'text': text,
        };
      },
      success: (Uri uri, String _) =>
          uri.path == '/item' && uri.queryParameters['id'] == '$parentId',
    );
  }

  /// Submits a story with [title] and either a link in [url] or a [text] body.
  ///
  /// Returns true only when Hacker News redirects to the newest stories.
  Future<bool> submit({required String title, String? url, String? text}) {
    return _postForm(
      path: 'submitlink',
      action: 'r',
      data: (Element form) {
        // The shared /r endpoint needs both hidden fields from this form.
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
      success: (Uri uri, String _) => uri.path == '/newest',
    );
  }

  /// Sends an edit for [id] and checks where Hacker News redirects the user.
  ///
  /// A link to the edited item confirms the edit. A return to the editor
  /// requires a matching copy of [text] in the saved form.
  Future<bool> edit({required int id, String? text}) {
    return _postForm(
      path: 'edit',
      id: id,
      action: 'xedit',
      data: (Element form) {
        // Reject the token if the form explicitly names a different item.
        final String? hmac = _hidden(form, 'hmac');
        final String? item = _hidden(form, 'id');
        if (hmac == null || (item != null && item != '$id')) return null;
        return EditPostData(hmac: hmac, id: id, text: text).toJson();
      },
      success: (Uri uri, String cookie) async {
        // A thread link identifies the edited comment by its fragment.
        if (uri.path == '/item' && uri.fragment == '$id') {
          return RegExp(r'^id=[1-9][0-9]*$').hasMatch(uri.query);
        }
        if (uri.query != 'id=$id' || uri.hasFragment) return false;
        if (uri.path == '/item') return true;
        if (uri.path != '/edit' || text == null) return false;

        // Returning to the form can also mean validation failed. Read back
        // the saved text in the same session without repeating the POST.
        final ({Document page, String cookie})? saved = await readActionPage(
          uri,
          _authRepository,
        );
        if (saved == null ||
            saved.cookie != cookie ||
            saved.page.querySelector('.error, [role="alert"]') != null) {
          return false;
        }
        // Confirm the item ID before comparing the decoded textarea contents.
        final Element? form = saved.page.querySelector(
          'form[action="xedit"], form[action="/xedit"]',
        );
        if (form == null || _hidden(form, 'id') != '$id') return false;
        final String? value = form.querySelector('textarea[name="text"]')?.text;
        if (value == null) return false;
        // An empty editor cannot confirm a whitespace-only submission.
        final String submitted = _normalizedEditText(text);
        return submitted.isNotEmpty && _normalizedEditText(value) == submitted;
      },
    );
  }

  /// A comparison copy of [text] with LF line endings and trailing whitespace
  /// removed. Indentation and internal spacing remain significant.
  static String _normalizedEditText(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trimRight();

  /// The value of the first hidden input named [name] in [form], or null
  /// if the field is missing or empty.
  static String? _hidden(Element form, String name) {
    final String? value = form
        .querySelector('input[type="hidden"][name="$name"]')
        ?.attributes['value'];
    return value == null || value.isEmpty ? null : value;
  }

  /// Loads the form at [path] for the optional item [id] and posts it at most
  /// once to [action].
  ///
  /// [data] builds the allowed fields from the matching form or returns null
  /// to cancel the write. [success] receives the same-origin redirect and
  /// the cookie used for the POST so it can verify the result if needed.
  /// Returns false if the request fails or the result cannot be confirmed.
  Future<bool> _postForm({
    required String path,
    required String action,
    required Map<String, dynamic>? Function(Element) data,
    required FutureOr<bool> Function(Uri, String) success,
    int? id,
  }) async {
    try {
      final Uri page = Uri.https(
        authority,
        path,
        id == null ? null : <String, String>{'id': '$id'},
      );
      final ({Document page, String cookie})? response = await readActionPage(
        page,
        _authRepository,
      );
      if (response == null) return false;
      // A renewed session may have supplied a new cookie and form together.
      final String cookie = response.cookie;

      // Only send the expected fields to the fixed Hacker News endpoint.
      final Element? form = response.page.querySelector(
        'form[action="$action"], form[action="/$action"]',
      );
      if (form == null) return false;
      final Map<String, dynamic>? fields = data(form);
      // A logout or account switch can happen while the form is loading.
      if (fields == null ||
          await _authRepository.savedSessionCookie() != cookie) {
        return false;
      }

      // Construct the target from the known action to keep credentials on HN.
      final Uri target = Uri.https(authority, action);
      final Response<String> result = await dio.postUri<String>(
        target,
        options: sessionOptions(
          cookie,
        ).copyWith(contentType: Headers.formUrlEncodedContentType),
        data: fields,
      );
      if (await rejectedAction(result, cookie, _authRepository)) return false;

      final String? location = result.headers.value(HttpHeaders.locationHeader);
      if (result.statusCode != HttpStatus.found || location == null) {
        return false;
      }
      // Resolve relative redirects before checking the origin or reading back.
      final Uri destination = target.resolve(location);
      return destination.isScheme('https') &&
          destination.authority == authority &&
          await success(destination, cookie);
    } on Exception catch (error) {
      // A request error may include the cookie or the contents of the form.
      logError('failed to post $action: ${error.runtimeType}');
      return false;
    }
  }

  /// The log label shared by replies, story submissions and edits.
  @override
  String get logIdentifier => 'PostRepository';
}

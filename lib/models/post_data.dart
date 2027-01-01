mixin PostDataMixin {
  Map<String, dynamic> toJson();
}

class LoginPostData with PostDataMixin {
  LoginPostData({required this.acct, required this.pw, required this.goto});

  final String acct;
  final String pw;
  final String goto;

  @override
  Map<String, dynamic> toJson() {
    return <String, dynamic>{'acct': acct, 'pw': pw, 'goto': goto};
  }
}

class SubmitPostData with PostDataMixin {
  SubmitPostData({
    required this.fnid,
    required this.fnop,
    required this.title,
    this.url,
    this.text,
  }) : assert(
         (url != null && text == null) || (url == null && text != null),
         'URL and text cannot be submitted at the same time',
       );

  final String fnid;
  final String fnop;
  final String title;
  final String? url;
  final String? text;

  @override
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fnid': fnid,
      'fnop': fnop,
      'title': title,
      'url': url,
      'text': text,
    };
  }
}

class EditPostData with PostDataMixin {
  EditPostData({required this.hmac, required this.id, this.text});

  final String hmac;
  final int id;
  final String? text;

  @override
  Map<String, dynamic> toJson() {
    return <String, dynamic>{'hmac': hmac, 'id': id, 'text': text};
  }
}

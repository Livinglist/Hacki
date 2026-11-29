import 'package:hacki/models/item/item.dart';

extension ItemLinkExtension on Item {
  String linkText(String link, {required bool includeTitle}) {
    final String title = this.title.trim();
    return includeTitle && title.isNotEmpty ? '$title - $link' : link;
  }
}

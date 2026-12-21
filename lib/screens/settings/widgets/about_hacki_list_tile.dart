import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/settings/cat_gallery_screen.dart';
import 'package:material_ui/material_ui.dart';

class AboutHackiListTile extends StatelessWidget {
  const AboutHackiListTile({
    required this.subtitle,
    required this.onTap,
    required this.onToggleDevMode,
    super.key,
  });

  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onToggleDevMode;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text('About'.i18n),
      subtitle: Text(subtitle),
      onTap: onTap,
      onLongPress: () {
        if (subtitle != Constants.catGalleryHint) {
          onToggleDevMode();
          return;
        }
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const CatGalleryScreen()),
        );
      },
    );
  }
}

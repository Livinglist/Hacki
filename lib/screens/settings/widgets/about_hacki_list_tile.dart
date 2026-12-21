import 'package:flutter/services.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/settings/cat_gallery_screen.dart';
import 'package:material_ui/material_ui.dart';

class AboutHackiListTile extends StatelessWidget {
  const AboutHackiListTile({
    required this.subtitle,
    required this.onTap,
    required this.onToggleDevMode,
    this.photos,
    super.key,
  });

  final String subtitle;
  final Future<List<String>>? photos;
  final VoidCallback onTap;
  final VoidCallback onToggleDevMode;

  static final Future<List<String>> _bundledPhotos = _loadPhotos();

  static Future<List<String>> _loadPhotos() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
      rootBundle,
    );
    final Set<String> assets = manifest.listAssets().toSet();
    return Constants.galleryTiles.where(assets.contains).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (subtitle != Constants.catGalleryHint) {
      return _tile(subtitle, onToggleDevMode);
    }
    return FutureBuilder<List<String>>(
      future: photos ?? _bundledPhotos,
      builder: (BuildContext context, AsyncSnapshot<List<String>> snapshot) {
        final List<String>? paths = snapshot.data;
        if (paths == null || paths.isEmpty) {
          return _tile(Constants.fallbackMagicWord, onToggleDevMode);
        }
        return _tile(subtitle, () {
          Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => CatGalleryScreen(photos: paths),
            ),
          );
        });
      },
    );
  }

  Widget _tile(String phrase, VoidCallback onLongPress) {
    return ListTile(
      title: Text('About'.i18n),
      subtitle: Text(phrase),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

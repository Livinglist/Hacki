import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class CatGalleryScreen extends StatelessWidget {
  const CatGalleryScreen({super.key});

  static const int _side = 4;

  static void open(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const CatGalleryScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).shortestSide / _side;
    final int tileWidth = (width * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    final List<String> descriptions = <String>[
      'Cat lying belly up on a black backpack'.i18n,
      'Cat curled up asleep on a black backpack'.i18n,
      'Cat sitting on a yellow bag in a cubby'.i18n,
      'Cat resting on a brown bag'.i18n,
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).canvasColor,
        title: Text('The cutest cat in the world'.i18n),
      ),
      body: SafeArea(
        child: Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: GridView.builder(
              padding: const EdgeInsets.all(Dimens.pt8),
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _side,
                mainAxisSpacing: Dimens.pt4,
                crossAxisSpacing: Dimens.pt4,
              ),
              itemCount: _side * _side,
              itemBuilder: (BuildContext context, int index) {
                final int row = index ~/ _side;
                final int column = index % _side;
                final int photo = (row + column) % _side;
                return Image.asset(
                  Constants.galleryTiles[photo],
                  cacheWidth: tileWidth,
                  fit: BoxFit.cover,
                  semanticLabel: descriptions[photo],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/cat_gallery/gallery_video.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class CatGalleryScreen extends StatelessWidget {
  const CatGalleryScreen({super.key});

  static const int _columns = 2;

  static void open(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const CatGalleryScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? captionStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.metadataColor,
    );
    final double width = MediaQuery.sizeOf(context).shortestSide / _columns;
    final int tileWidth = (width * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    final List<String> descriptions = <String>[
      'Cat lying belly up on a black backpack'.i18n,
      'Cat curled up asleep on a black backpack'.i18n,
      'Cat sitting on a yellow bag in a cubby'.i18n,
      'Cat resting on a brown bag'.i18n,
      'Taro sleeping on her back beside a gray blanket'.i18n,
      'Taro sharing a cushion with a cream-colored dog'.i18n,
      'Taro looking at the camera with a white dog behind her'.i18n,
      'Taro asleep on a fluffy gray blanket'.i18n,
      'Taro on a green sofa with a brown dog behind her'.i18n,
      'Taro and a dog curled up asleep, back to back'.i18n,
      'Taro and a dog napping together on a pet bed'.i18n,
      'Taro curled up on an orange plaid blanket'.i18n,
    ];
    final Widget grid = GridView.builder(
      primary: false,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns,
        mainAxisSpacing: Dimens.pt4,
        crossAxisSpacing: Dimens.pt4,
      ),
      itemCount: Constants.galleryTiles.length,
      itemBuilder: (BuildContext context, int index) => Image.asset(
        Constants.galleryTiles[index],
        cacheWidth: tileWidth,
        fit: BoxFit.cover,
        semanticLabel: descriptions[index],
      ),
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.canvasColor,
        title: Text('The cutest cat in the world'.i18n),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: constraints.biggest.shortestSide,
                      child: Padding(
                        padding: const EdgeInsets.all(Dimens.pt8),
                        child: Column(
                          children: <Widget>[
                            grid,
                            SizedBoxes.pt4,
                            const GalleryVideo(),
                            SizedBoxes.pt8,
                            Text(
                              'February 11, 2022'.i18n,
                              textAlign: TextAlign.center,
                              style: captionStyle,
                            ),
                            Text(
                              'Taro kept me company while I worked on Hacki.'
                                  .i18n,
                              textAlign: TextAlign.center,
                              style: captionStyle,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const _Tribute(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Tribute extends StatelessWidget {
  const _Tribute();

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 500),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Dimens.pt24,
          Dimens.pt12,
          Dimens.pt24,
          Dimens.pt24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Taro', style: textTheme.titleLarge),
            SizedBoxes.pt4,
            Text(
              'October 2020 – November 2026'.i18n,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall,
            ),
            SizedBoxes.pt16,
            Text(
              'Our backpacks were your favorite place to nap. Now, every '
                      'time we set one down, we wish you were here to curl up '
                      'on it again.'
                  .i18n,
              textAlign: TextAlign.center,
            ),
            SizedBoxes.pt12,
            Text(
              'Thank you for teaching us what unconditional love feels like.'
                  .i18n,
              textAlign: TextAlign.center,
            ),
            SizedBoxes.pt12,
            Text('We miss you, Taro.'.i18n, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

import 'package:hacki/config/constants.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class CatGalleryScreen extends StatelessWidget {
  const CatGalleryScreen({super.key});

  static const int _side = 2;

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
    final Widget grid = GridView.builder(
      primary: false,
      padding: const EdgeInsets.all(Dimens.pt8),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _side,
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
        backgroundColor: Theme.of(context).canvasColor,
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
                    SizedBox.square(
                      dimension: constraints.biggest.shortestSide,
                      child: grid,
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
              'Taro was my cat. She loved sleeping on our backpacks. '
                      'Sometimes she curled up with her nose tucked into her '
                      'tail. Other times she stretched out on her back as if '
                      'the whole bag belonged to her.'
                  .i18n,
              textAlign: TextAlign.center,
            ),
            SizedBoxes.pt12,
            Text(
              'These are the little moments I want to remember. An ordinary '
                      'day, a backpack on the floor, and Taro fast asleep on '
                      'top of it.'
                  .i18n,
              textAlign: TextAlign.center,
            ),
            SizedBoxes.pt12,
            Text(
              'She taught us what unconditional love feels like. '
                      'We miss you, Taro.'
                  .i18n,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

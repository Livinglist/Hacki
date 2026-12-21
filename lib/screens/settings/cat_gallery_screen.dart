import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class CatGalleryScreen extends StatelessWidget {
  const CatGalleryScreen({required this.photos, super.key});

  static const int _side = 4;
  final List<String> photos;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).canvasColor,
        title: const Text('The cutest cat in the world'),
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
                final int photo = (row + column) % photos.length;
                return Image.asset(
                  photos[photo],
                  fit: BoxFit.cover,
                  semanticLabel: 'Cat photo ${photo + 1} of ${photos.length}',
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

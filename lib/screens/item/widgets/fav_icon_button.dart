import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/discoverable_feature.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class FavIconButton extends StatelessWidget {
  const FavIconButton({required this.storyId, super.key});

  final int storyId;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<FavCubit, FavState>(
      builder: (BuildContext context, FavState favState) {
        L10n.watch(context);
        final bool isFav = favState.favIds.contains(storyId);
        return IconButton(
          tooltip: 'screenAddToFavorites'.i18n,
          icon: CustomDescribedFeatureOverlay(
            tapTarget: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
            feature: DiscoverableFeature.addStoryToFavList,
            contentLocation: ContentLocation.below,
            child: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.onSurface,
            ),
          ),
          onPressed: () {
            HapticFeedbackUtils.light();
            if (isFav) {
              context.read<FavCubit>().removeFav(storyId);
            } else {
              context.read<FavCubit>().addFav(storyId);
            }
          },
        );
      },
    );
  }
}

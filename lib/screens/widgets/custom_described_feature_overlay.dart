import 'dart:async';

import 'package:feature_discovery/feature_discovery.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/models/discoverable_feature.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class CustomDescribedFeatureOverlay extends StatelessWidget {
  const CustomDescribedFeatureOverlay({
    required this.feature,
    required this.child,
    required this.tapTarget,
    super.key,
    this.contentLocation = ContentLocation.trivial,
    this.onComplete,
  });

  final DiscoverableFeature feature;
  final Widget tapTarget;
  final Widget child;
  final ContentLocation contentLocation;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return DescribedFeatureOverlay(
      enablePulsingAnimation: !MediaQuery.of(context).disableAnimations,
      barrierDismissible: false,
      featureId: feature.featureId,
      overflowMode: OverflowMode.extendBackground,
      targetColor: Theme.of(context).colorScheme.primaryContainer,
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      tapTarget: tapTarget,
      title: Text(
        feature.title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: TextTheme.of(context).bodyMedium?.fontFamily,
        ),
      ),
      description: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            feature.description,
            style: TextStyle(
              fontSize: TextDimens.pt16,
              color: Theme.of(context).colorScheme.onSurface,
              fontFamily: TextTheme.of(context).bodyMedium?.fontFamily,
            ),
          ),
          SizedBoxes.pt6,
          Text(
            'Tap anywhere inside to dismiss'.i18n,
            style: TextStyle(
              fontSize: TextDimens.pt12,
              color: Theme.of(context).hintColor,
              fontFamily: TextTheme.of(context).bodyMedium?.fontFamily,
            ),
          ),
        ],
      ),
      contentLocation: contentLocation,
      onBackgroundTap: () {
        HapticFeedbackUtils.light();
        FeatureDiscovery.completeCurrentStep(context);
        onComplete?.call();
        return Future<bool>.value(true);
      },
      onComplete: () async {
        HapticFeedbackUtils.light();
        onComplete?.call();
        return true;
      },
      child: child,
    );
  }
}

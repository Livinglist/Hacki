import 'package:hacki/config/app_environment.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class BuildBranchWatermark extends StatelessWidget {
  const BuildBranchWatermark({
    required this.child,
    super.key,
    this.branchName = AppEnvironment.buildBranch,
  });

  final Widget child;
  final String branchName;

  @override
  Widget build(BuildContext context) {
    if (branchName == 'master') return child;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        Positioned(
          top: Dimens.zero,
          left: Dimens.zero,
          right: Dimens.zero,
          child: IgnorePointer(
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Dimens.pt8),
                  child: Text(
                    branchName.isEmpty ? 'unknown' : branchName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      inherit: false,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.5),
                      fontFamily: 'UbuntuMono',
                      fontSize: TextDimens.pt10,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

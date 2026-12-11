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
        // Keep controls below the label without moving the watermark when
        // routes or dialogs replace the app's content.
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding:
                MediaQuery.paddingOf(context) +
                const EdgeInsets.only(top: Dimens.pt20),
          ),
          child: child,
        ),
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
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Palette.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(Dimens.pt4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Dimens.pt6,
                        vertical: Dimens.pt3,
                      ),
                      child: Text(
                        branchName.isEmpty ? 'unknown' : branchName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          inherit: false,
                          color: Palette.white,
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
          ),
        ),
      ],
    );
  }
}

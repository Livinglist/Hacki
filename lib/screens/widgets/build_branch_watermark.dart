import 'package:hacki/config/app_environment.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class BuildBranchWatermark extends StatelessWidget {
  const BuildBranchWatermark({
    required this.child,
    super.key,
    this.branchName = AppEnvironment.buildBranch,
    this.commitSha = AppEnvironment.buildSha,
  });

  final Widget child;
  final String branchName;

  /// The watermark shows the first seven characters after the branch name.
  final String commitSha;

  @override
  Widget build(BuildContext context) {
    if (branchName == 'master') return child;

    final String shortSha = commitSha.length > 7
        ? commitSha.substring(0, 7)
        : commitSha;

    Text label(String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        inherit: false,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        fontFamily: 'UbuntuMono',
        fontSize: TextDimens.pt10,
        fontWeight: FontWeight.w600,
        height: 1.2,
      ),
    );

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
                  // Keep the hash visible even on long branches.
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    spacing: Dimens.pt5,
                    children: <Widget>[
                      Flexible(
                        child: label(
                          branchName.isEmpty ? 'unknown' : branchName,
                        ),
                      ),
                      if (shortSha.isNotEmpty) label('($shortSha)'),
                    ],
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

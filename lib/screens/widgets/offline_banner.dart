import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/services/services.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.shouldShowExitButton = false});

  final bool shouldShowExitButton;

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<StoriesBloc, StoriesState>(
      buildWhen: (StoriesState previous, StoriesState current) =>
          previous.isOfflineReading != current.isOfflineReading,
      builder: (BuildContext context, StoriesState state) {
        L10n.watch(context);
        if (state.isOfflineReading) {
          return MaterialBanner(
            dividerColor: Palette.transparent,
            content: Text(
              shouldShowExitButton
                  ? 'You are currently in offline mode. Exit '
                            'to fetch latest stories.'
                        .i18n
                  : 'You are currently in offline mode.'.i18n,
              textAlign: shouldShowExitButton
                  ? TextAlign.left
                  : TextAlign.center,
            ),
            backgroundColor: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.3),
            actions: <Widget>[
              if (shouldShowExitButton)
                TextButton(
                  onPressed: () {
                    showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (BuildContext context) {
                        L10n.watch(context);
                        return AlertDialog(
                          title: Text('Exit offline mode?'.i18n),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () => context.pop(false),
                              child: Text('Cancel'.i18n),
                            ),
                            TextButton(
                              onPressed: () => context.pop(true),
                              child: Text(
                                'Yes'.i18n,
                                style: const TextStyle(color: Palette.red),
                              ),
                            ),
                          ],
                        );
                      },
                    ).then((bool? value) {
                      if (context.mounted && (value ?? false)) {
                        context.read<StoriesBloc>().add(
                          StoriesExitOfflineMode(),
                        );
                        context.read<AuthBloc>().add(AuthInitialize());
                        context.read<PinCubit>().init();
                        WebAnalyzer.cacheMap.clear();
                      }
                    });
                  },
                  child: Text('Exit'.i18n),
                )
              else
                Container(),
            ],
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

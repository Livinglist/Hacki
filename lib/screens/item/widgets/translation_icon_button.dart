import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/translation/translation_cubit.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:material_ui/material_ui.dart';

/// The preference enables translation; this action only changes its display.
class TranslationIconButton extends StatelessWidget {
  const TranslationIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final TranslationCubit? cubit = context.watch<TranslationCubit?>();
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<TranslationCubit, TranslationState>(
      bloc: cubit,
      builder: (BuildContext context, TranslationState state) {
        if (!state.configured) return const SizedBox.shrink();
        return IconButton(
          tooltip: !state.available
              ? 'Translation is not available on this device.'.i18n
              : state.enabled
              ? 'Hide translation'.i18n
              : 'Show translation'.i18n,
          isSelected: state.enabled && state.available,
          color: state.enabled ? Theme.of(context).colorScheme.primary : null,
          onPressed: state.available ? cubit.toggle : null,
          icon: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              const Icon(Icons.translate),
              if (state.enabled && state.pendingCount > 0)
                const Positioned(
                  right: -3,
                  bottom: -3,
                  child: SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

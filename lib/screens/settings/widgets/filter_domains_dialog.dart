import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:material_ui/material_ui.dart';

class FilterDomainsDialog extends StatelessWidget {
  const FilterDomainsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        'Filter Domains'.i18n,
        style: const TextStyle(fontSize: TextDimens.pt16),
      ),
      content: BlocBuilder<FilterCubit, FilterState>(
        builder: (BuildContext context, FilterState state) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CenteredText(
                text:
                    'Stories from these domains and their subdomains '
                            'will be hidden.'
                        .i18n,
              ),
              if (state.domains.isNotEmpty) ...<Widget>[
                SizedBoxes.pt12,
                Wrap(
                  spacing: Dimens.pt4,
                  children: <Widget>[
                    for (final String domain in state.domains)
                      ActionChip(
                        avatar: const Icon(Icons.close, size: TextDimens.pt14),
                        label: Text(domain),
                        onPressed: () =>
                            context.read<FilterCubit>().removeDomain(domain),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            final FilterCubit filterCubit = context.read<FilterCubit>();
            showDialog<void>(
              context: context,
              builder: (BuildContext context) =>
                  BlocProvider<FilterCubit>.value(
                    value: filterCubit,
                    child: const _AddDomainDialog(),
                  ),
            );
          },
          child: Text('Add domain'.i18n),
        ),
        TextButton(onPressed: context.pop, child: Text('Okay'.i18n)),
      ],
    );
  }
}

class _AddDomainDialog extends StatefulWidget {
  const _AddDomainDialog();

  @override
  State<_AddDomainDialog> createState() => _AddDomainDialogState();
}

class _AddDomainDialogState extends State<_AddDomainDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _hasError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Add domain'.i18n),
      content: TextField(
        autofocus: true,
        controller: _controller,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        onSubmitted: (String _) => _onConfirmTapped(),
        onChanged: (String _) {
          if (_hasError) setState(() => _hasError = false);
        },
        decoration: InputDecoration(
          hintText: 'example.com',
          errorText: _hasError
              ? 'Enter a valid domain or website URL.'.i18n
              : null,
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: context.pop, child: Text('Cancel'.i18n)),
        TextButton(onPressed: _onConfirmTapped, child: Text('Confirm'.i18n)),
      ],
    );
  }

  void _onConfirmTapped() {
    if (!context.read<FilterCubit>().addDomain(_controller.text)) {
      setState(() => _hasError = true);
      return;
    }
    context.pop();
  }
}

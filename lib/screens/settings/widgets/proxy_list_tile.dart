import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hacki/cubits/cubits.dart';
import 'package:hacki/l10n/l10n.dart';
import 'package:hacki/screens/settings/widgets/proxy_settings_dialog.dart';
import 'package:material_ui/material_ui.dart';

class ProxyListTile extends StatelessWidget {
  const ProxyListTile({super.key});

  @override
  Widget build(BuildContext context) {
    L10n.watch(context);
    return BlocBuilder<NetworkProxyCubit, NetworkProxyState>(
      builder: (BuildContext context, NetworkProxyState state) {
        L10n.watch(context);
        return ListTile(
          title: Text('settingsProxy'.i18n),
          subtitle: state.proxy.isActive ? Text(state.proxy.address) : null,
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => const ProxySettingsDialog(),
          ),
        );
      },
    );
  }
}

import 'dart:math' show pi, sin;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hacki/blocs/blocs.dart';
import 'package:hacki/config/constants.dart';
import 'package:hacki/extensions/extensions.dart';
import 'package:hacki/models/status.dart';
import 'package:hacki/screens/screens.dart';
import 'package:hacki/screens/widgets/widgets.dart';
import 'package:hacki/styles/styles.dart';
import 'package:hacki/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class LoginDialog extends StatefulWidget {
  const LoginDialog({this.reauthenticate, super.key});

  final String? reauthenticate;

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog>
    with SingleTickerProviderStateMixin, ItemActionMixin {
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  /// Drives the checkbox and its label together for either login button.
  late final AnimationController agreementShake;

  @override
  void initState() {
    super.initState();
    agreementShake = AnimationController(
      vsync: this,
      duration: AppDurations.ms400,
    );
  }

  @override
  void dispose() {
    agreementShake.dispose();
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  /// Restarts the reminder on each tap while the agreement is unchecked.
  void shakeAgreement() {
    FocusScope.of(context).unfocus();
    HapticFeedbackUtils.error();
    agreementShake.forward(from: 0);
  }

  void login() {
    final String username = usernameController.text;
    final String password = passwordController.text;
    if (username.isNotEmpty && password.isNotEmpty) {
      context.read<AuthBloc>().add(
        AuthLogin(username: username, password: password),
      );
    }
  }

  Future<void> webLogin() async {
    FocusScope.of(context).unfocus();
    final String? session = await HnLoginScreen.open(context);
    if (session == null || !mounted) return;
    context.read<AuthBloc>().add(AuthWebLogin(session));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (AuthState previous, AuthState current) =>
          previous.status.isLoading && current.status.isSuccessful,
      listener: (BuildContext context, AuthState state) {
        if (state.isLoggedIn) {
          context.pop();
          showSnackBar(
            content: 'Logged in successfully! {face}'.i18nWith(<String, Object>{
              'face': Constants.happyFace,
            }),
          );
        }
      },
      builder: (BuildContext context, AuthState state) {
        final String? account = widget.reauthenticate;
        final bool canLogin = account != null || state.agreedToEULA;
        final ThemeData theme = Theme.of(context);
        final ButtonStyle loginStyle = ElevatedButton.styleFrom(
          backgroundColor: canLogin ? theme.colorScheme.primary : Palette.grey,
          foregroundColor: theme.colorScheme.onPrimary,
          textStyle: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        );

        final Widget webButton = ElevatedButton(
          onPressed: canLogin ? webLogin : shakeAgreement,
          style: loginStyle,
          child: Text(
            'Log in on Hacker News'.i18n,
            textAlign: TextAlign.center,
          ),
        );
        if (account != null && !state.status.isLoading) {
          return AlertDialog(
            title: state.status.hasError ? Text(Constants.errorMessage) : null,
            content: Text(
              'Log in again as {username}, then retry your action. {face}'
                  .i18nWith(<String, Object>{
                    'username': account,
                    'face': Constants.sadFace,
                  }),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => context.pop(),
                child: Text('Cancel'.i18n),
              ),
              webButton,
            ],
          );
        }
        return SimpleDialog(
          children: <Widget>[
            if (state.status.isLoading)
              SizedBox(
                height: Dimens.pt36,
                width: Dimens.pt36,
                child: Center(
                  child: CircularProgressIndicator(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              )
            else if (!state.isLoggedIn) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Dimens.pt18),
                child: TextField(
                  controller: usernameController,
                  cursorColor: Theme.of(context).colorScheme.primary,
                  autocorrect: false,
                  autofillHints: const <String>[AutofillHints.username],
                  decoration: InputDecoration(hintText: 'Username'.i18n),
                ),
              ),
              const SizedBox(height: Dimens.pt16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Dimens.pt18),
                child: TextField(
                  controller: passwordController,
                  cursorColor: Theme.of(context).colorScheme.primary,
                  obscureText: true,
                  autocorrect: false,
                  autofillHints: const <String>[AutofillHints.password],
                  decoration: InputDecoration(hintText: 'Password'.i18n),
                ),
              ),
              const SizedBox(height: Dimens.pt16),
              if (state.status == Status.failure)
                Padding(
                  padding: const EdgeInsets.only(
                    left: Dimens.pt18,
                    right: Dimens.pt6,
                  ),
                  child: Text(
                    Constants.loginErrorMessage,
                    style: const TextStyle(
                      color: Palette.grey,
                      fontSize: TextDimens.pt12,
                    ),
                  ),
                ),
              AnimatedBuilder(
                animation: agreementShake,
                builder: (BuildContext context, Widget? child) {
                  // Let each of the three shakes travel a little less.
                  final double t = agreementShake.value;
                  final double dx = Dimens.pt8 * (1 - t) * sin(6 * pi * t);
                  return Transform.translate(
                    offset: Offset(dx, 0),
                    child: child,
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    IconButton(
                      icon: Icon(
                        state.agreedToEULA
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        color: state.agreedToEULA
                            ? Theme.of(context).colorScheme.primary
                            : Palette.grey,
                      ),
                      onPressed: () {
                        agreementShake.reset();
                        context.read<AuthBloc>().add(AuthToggleAgreeToEULA());
                      },
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: 'I agree to '.i18n,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            WidgetSpan(
                              child: Transform.translate(
                                offset: const Offset(0, 1),
                                child: TapDownWrapper(
                                  onTap: () => LinkUtils.launch(
                                    Constants.endUserAgreementLink,
                                    context,
                                  ),
                                  child: Text(
                                    'End User Agreement'.i18n,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: Dimens.pt12),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(
                      onPressed: () {
                        context.pop();
                        context.read<AuthBloc>().add(AuthInitialize());
                      },
                      child: Text('Cancel'.i18n),
                    ),
                    ElevatedButton(
                      onPressed: canLogin ? login : shakeAgreement,
                      style: loginStyle,
                      child: Text('Log in'.i18n),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.pt18,
                  vertical: Dimens.pt6,
                ),
                child: Row(
                  spacing: Dimens.pt12,
                  children: <Widget>[
                    const Expanded(child: Divider()),
                    Text('or'.i18n, style: theme.textTheme.bodySmall),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Dimens.pt12),
                child: Center(child: webButton),
              ),
            ],
          ],
        );
      },
    );
  }
}

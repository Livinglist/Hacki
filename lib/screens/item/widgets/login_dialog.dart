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

/// Offers two ways to sign in and uses the web form for session renewal.
class LoginDialog extends StatefulWidget {
  /// Shows only the web option when [reauthenticate] names an active account.
  const LoginDialog({this.reauthenticate, super.key});

  /// The account shown in the renewal prompt, or null for a new login.
  ///
  /// [AuthBloc] checks the web session against the active account.
  final String? reauthenticate;

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> with ItemActionMixin {
  /// Keeps the typed username if the user cancels the web form.
  final TextEditingController usernameController = TextEditingController();

  /// Holds the native password until this dialog closes.
  final TextEditingController passwordController = TextEditingController();

  /// Releases the native form fields when the whole dialog closes.
  @override
  void dispose() {
    usernameController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  /// Submits a password login only when both form fields have a value.
  void login() {
    final String username = usernameController.text;
    final String password = passwordController.text;
    if (username.isNotEmpty && password.isNotEmpty) {
      context.read<AuthBloc>().add(
        AuthLogin(username: username, password: password),
      );
    }
  }

  /// Opens the Hacker News form and sends its cookie to [AuthBloc] to verify.
  ///
  /// Cancelling the form leaves this dialog and its fields intact.
  Future<void> webLogin() async {
    FocusScope.of(context).unfocus();
    final String? session = await HnLoginScreen.open(context);
    if (session == null || !mounted) return;
    context.read<AuthBloc>().add(AuthWebLogin(session));
  }

  /// Presents the agreement and login choices or a same-account retry prompt.
  @override
  Widget build(BuildContext context) {
    final Widget dialog = BlocConsumer<AuthBloc, AuthState>(
      // The account stays signed in during renewal. Ignore unrelated updates
      // to its profile or flags while waiting for the login to succeed.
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
        // Only the initial login asks the user to accept the agreement.
        final bool canLogin = account != null || state.agreedToEULA;
        final ThemeData theme = Theme.of(context);
        // Both ways to sign in share the same agreement state.
        final ButtonStyle loginStyle = ElevatedButton.styleFrom(
          backgroundColor: canLogin ? theme.colorScheme.primary : Palette.grey,
          foregroundColor: theme.colorScheme.onPrimary,
          textStyle: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        );

        // Both grey buttons stay tappable to explain how to proceed.
        void showAgreementReminder() {
          FocusScope.of(context).unfocus();
          context.showSnackBar(
            content: 'Please accept the End User Agreement to continue. {face}'
                .i18nWith(<String, Object>{'face': Constants.happyFace}),
          );
        }

        // Reuse the same button in the initial dialog and the retry prompt.
        final Widget webButton = ElevatedButton(
          onPressed: canLogin ? webLogin : showAgreementReminder,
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
              Row(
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
                      context.removeSnackBar();
                      context.read<AuthBloc>().add(AuthToggleAgreeToEULA());
                    },
                  ),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: 'I agree to '.i18n,
                            style: const TextStyle(fontWeight: FontWeight.w500),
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
                      onPressed: canLogin ? login : showAgreementReminder,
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
    if (widget.reauthenticate != null) return dialog;

    // Keep the reminder above the modal barrier and dismiss it with the
    // dialog. The success message uses the underlying screen's messenger.
    return ScaffoldMessenger(
      child: Scaffold(backgroundColor: Colors.transparent, body: dialog),
    );
  }
}

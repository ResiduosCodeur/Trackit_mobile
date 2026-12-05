import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'links.dart';
import 'ui.dart';

Future<Uri?> copiedLink(BuildContext c, TrackApi api) async {
  final text =
      (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
  final uri = Uri.tryParse(text);
  if (canImport(api.linkSite, uri) || canImport(api.site, uri)) return uri;
  if (c.mounted) {
    message(c, 'Copy a TrackIt invitation or password reset link first.');
  }
  return null;
}

Future<void> recovery(BuildContext c, TrackApi api, [String? token]) async {
  final reset = token != null;
  final ok = await formDialog(
    c,
    reset ? 'Choose a new password' : 'Forgot your password?',
    reset
        ? const [
            InputSpec('password', 'New password', secret: true),
            InputSpec('confirm', 'Confirm new password', secret: true),
          ]
        : const [InputSpec('email', 'Email address')],
    (v) async {
      if (reset &&
          (v['password'] != v['confirm'] || v['password']!.length < 8)) {
        throw const ApiError(
          'Use matching passwords of at least 8 characters.',
        );
      }
      if (reset && token.isEmpty) {
        throw const ApiError('Copy the complete reset link from your email.');
      }
      await api.request(
        '/api/auth/${reset ? 'reset' : 'forgot'}-password',
        method: 'POST',
        body: reset
            ? {'token': token, 'password': v['password']}
            : {'email': v['email']!.trim()},
      );
    },
    button: reset ? 'Save new password' : 'Send reset link',
  );
  if (ok && c.mounted) {
    message(
      c,
      reset ? 'Your password has been updated.' : 'If this account has a password, check your inbox for a reset link. It expires in 30 minutes.',
    );
  }
}

class AuthPage extends StatefulWidget {
  final TrackApi api;
  final VoidCallback authenticated;
  final ValueChanged<String> onInvite;
  const AuthPage({
    super.key,
    required this.api,
    required this.authenticated,
    required this.onInvite,
  });
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool signup = false, busy = false;
  String? error, invite;
  final values = <String, String>{};
  String validateUsername(String? input) {
    final name = input?.trim() ?? '';
    if (!RegExp(r'^[a-zA-Z0-9._-]{1,50}$').hasMatch(name)) {
      throw const ApiError(
        'Use 1–50 letters, numbers, periods, underscores, or hyphens.',
      );
    }
    return name;
  }

  Future<bool> chooseGoogleUsername(String token, String? initialError) async {
    if (!mounted) return false;
    return formDialog(
      context,
      'Choose your username',
      [
        InputSpec(
          'username',
          'Username',
          value: signup ? values['username'] ?? '' : '',
        ),
      ],
      (v) => widget.api.loginGoogle(
        token,
        username: validateUsername(v['username']),
      ),
      detail: initialError ?? 'Your group members will see this username.',
      button: 'Create account',
    );
  }

  Future<void> submit({bool google = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (google) {
        final token = await widget.api.googleToken();
        try {
          await widget.api.loginGoogle(token);
        } on GoogleUsernameRequired catch (e) {
          if (!await chooseGoogleUsername(token, e.hint)) return;
        }
      } else {
        final email = (values['email'] ?? '').trim(),
            password = values['password'] ?? '';
        if (email.isEmpty || password.isEmpty) {
          throw const ApiError('Enter your sign-in details.');
        }
        if (signup) {
          await widget.api.request(
            '/api/auth/signup',
            method: 'POST',
            body: {
              'email': email,
              'password': password,
              'name': values['name']?.trim(),
              'username': values['username']?.trim(),
            },
          );
        }
        await widget.api.login('credentials', {
          'email': email,
          'password': password,
        });
      }
      if (mounted) widget.authenticated();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> importLink() async {
    final uri = await copiedLink(context, widget.api);
    if (uri == null || !mounted) return;
    if (uri.path == '/reset-password') {
      await recovery(context, widget.api, uri.fragment);
      return;
    }
    final token = uri.pathSegments.last;
    widget.onInvite(token);
    setState(() => invite = 'Sign in or create an account to join this group.');
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      child: PageBody([
        Row(
          children: [
            art('logo-rupee', 32),
            const SizedBox(width: 10),
            title('TrackIt'),
          ],
        ),
        const Text(
          'Shared expenses, settled clearly',
          style: TextStyle(color: accent),
        ),
        const Text.rich(
          TextSpan(
            text: 'Every shared cost,\n',
            children: [
              TextSpan(
                text: 'kept in one ledger.',
                style: TextStyle(color: accent),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: 48,
            height: 1.08,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.4,
          ),
        ),
        note(
          'Split bills, log who paid, and watch balances settle in real time — no spreadsheets, no guesswork, no awkward reminders.',
        ),
        LayoutBuilder(
          builder: (context, box) {
            final cards = [
              for (final item in [
                (Icons.flight, 'Trips', 'One pot, no math at the gate'),
                (
                  Icons.home_outlined,
                  'Roommates',
                  'Rent and bills, split evenly',
                ),
                (
                  Icons.restaurant,
                  'Dinners',
                  'Even the one who skipped dessert',
                ),
              ])
                panel([
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: strong.withValues(alpha: .20),
                      child: Icon(item.$1, size: 18, color: accent),
                    ),
                  ),
                  stacked([title(item.$2, 16), note(item.$3)], gap: 4),
                ], padding: 16),
            ];
            if (MediaQuery.sizeOf(context).width < 640) return stacked(cards);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [for (final card in cards) Expanded(child: card)],
            );
          },
        ),
        Align(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: panel([
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: fieldColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    for (final tab in [false, true])
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: tab == signup ? ink : muted,
                            backgroundColor: tab == signup
                                ? strong.withValues(alpha: .25)
                                : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  signup = tab;
                                  error = null;
                                }),
                          child: Text(tab ? 'Create account' : 'Sign in'),
                        ),
                      ),
                  ],
                ),
              ),
              title(signup ? 'Start your ledger' : 'Welcome back'),
              note(
                invite ??
                    (signup
                        ? 'Takes under a minute. No card required.'
                        : 'Sign in to see your groups and balances.'),
              ),
              for (final spec in [
                if (signup) ...[
                  InputSpec('name', 'Name', value: values['name'] ?? ''),
                  InputSpec(
                    'username',
                    'Username',
                    value: values['username'] ?? '',
                  ),
                ],
                InputSpec(
                  'email',
                  signup ? 'Email' : 'Email or username',
                  value: values['email'] ?? '',
                ),
                InputSpec(
                  'password',
                  'Password',
                  secret: true,
                  value: values['password'] ?? '',
                ),
              ])
                Entry(spec, (v) {
                  values[spec.key] = v;
                  if (error != null) setState(() => error = null);
                }, key: ValueKey(spec.key)),
              if (!signup)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => recovery(c, widget.api),
                    child: const Text('Forgot password?'),
                  ),
                ),
              if (error != null)
                Text(error!, style: const TextStyle(color: negative)),
              FilledButton(
                onPressed: busy ? null : () => submit(),
                child: Text(
                  busy
                      ? 'Please wait…'
                      : signup
                      ? 'Create account'
                      : 'Sign in',
                ),
              ),
              const Center(
                child: Text('OR', style: TextStyle(color: muted)),
              ),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        if (const bool.fromEnvironment(
                          'TRACKIT_GOOGLE_ENABLED',
                        )) {
                          submit(google: true);
                        } else {
                          message(
                            c,
                            'Google sign-in has not been configured for this build. Sign in with your email or username.',
                          );
                        }
                      },
                icon: Image.asset(
                  'assets/images/google-g.png',
                  width: 18,
                  height: 18,
                  excludeFromSemantics: true,
                ),
                label: const Text('Continue with Google'),
              ),
            ], padding: 28),
          ),
        ),
        TextButton.icon(
          onPressed: importLink,
          icon: const Icon(Icons.link),
          label: const Text('Open copied invite or reset link'),
        ),
      ]),
    ),
  );
}

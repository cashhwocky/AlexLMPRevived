import 'dart:async';
import 'alex_cloud.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = String.fromEnvironment('ALEX_AUTH_URL');
const _key = String.fromEnvironment('ALEX_AUTH_PUBLIC_KEY');
const _redirect = 'com.alexlmp.app.revived://account-callback';

class _SecureSession extends LocalStorage {
  final _storage = const FlutterSecureStorage();
  final String _sessionKey = 'alexlmp.account.session';
  @override
  Future<void> initialize() async {}
  @override
  Future<String?> accessToken() => _storage.read(key: _sessionKey);
  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _sessionKey);
  @override
  Future<void> persistSession(String value) =>
      _storage.write(key: _sessionKey, value: value);
  @override
  Future<void> removePersistedSession() => _storage.delete(key: _sessionKey);
}

/// Independent from every music provider. Never gates playback.
class AlexAccount extends ChangeNotifier {
  AlexAccount._();
  static final instance = AlexAccount._();
  SupabaseClient? client;
  bool initializing = true;
  bool recovery = false;
  String? notice;
  User? get user => client?.auth.currentUser;
  bool get configured => _url.isNotEmpty && _key.isNotEmpty &&
      Uri.tryParse(_url)?.scheme == 'https';

  Future<void> initialize() async {
    try {
      if (!configured) return;
      await Supabase.initialize(
        url: _url,
        anonKey: _key,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          localStorage: _SecureSession(),
        ),
      );
      client = Supabase.instance.client;
      client!.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.passwordRecovery) recovery = true;
        if (state.event == AuthChangeEvent.signedOut) recovery = false;
        notice = null;
        notifyListeners();
      }, onError: (Object error) {
        notice = 'Account connection interrupted. Your music is unaffected.';
        notifyListeners();
      });
    } catch (_) {
      notice = 'Account service could not start. Music remains available.';
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  void finishRecovery() {
    recovery = false;
    notifyListeners();
  }
}

class AlexAccountTile extends StatelessWidget {
  const AlexAccountTile({super.key});
  @override
  Widget build(BuildContext context) {
    final account = AlexAccount.instance;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => Card(
        child: ListTile(
          leading: const Icon(Icons.account_circle_outlined),
          title: const Text('AlexLMP Account'),
          subtitle: Text(account.user?.email ??
              'Sign in separately from music providers'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AlexAccountScreen()),
          ),
        ),
      ),
    );
  }
}

class AlexAccountScreen extends StatefulWidget {
  final bool startWithGoogle;
  const AlexAccountScreen({super.key, this.startWithGoogle = false});
  @override
  State<AlexAccountScreen> createState() => _AlexAccountScreenState();
}

class _AlexAccountScreenState extends State<AlexAccountScreen> {
  final account = AlexAccount.instance;
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool create = false;
  bool hide = true;
  String? message;

  @override
  void initState() {
    super.initState();
    if (widget.startWithGoogle) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && account.client != null && account.user == null) unawaited(google());
    });
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() operation) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await operation();
    } on AuthException {
      if (mounted) setState(() {
        message = 'Account request failed. Check your details or try again.';
      });
    } catch (_) {
      if (mounted) setState(() {
        message = 'Could not complete the account request. Try again later.';
      });
    } finally {
      if (mounted) setState(() { busy = false; });
    }
  }

  Future<void> google() => perform(() async {
    final opened = await account.client!.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: _redirect,
      scopes: 'openid email profile',
    );
    if (mounted) setState(() {
      message = opened
          ? 'Finish signing in in your browser, then return to AlexLMP.'
          : 'Could not open the sign-in page.';
    });
  });

  Future<void> submit() => perform(() async {
    final address = email.text.trim();
    if (address.isEmpty || password.text.isEmpty ||
        (create && password.text.length < 8)) {
      if (mounted) setState(() {
        message = 'Enter your email and password (at least 8 characters for a new account).';
      });
      return;
    }
    if (create) {
      final result = await account.client!.auth.signUp(
        email: address, password: password.text, emailRedirectTo: _redirect,
      );
      if (mounted && result.session == null) setState(() {
        message = 'Check your email to confirm your account, then return here.';
      });
    } else {
      await account.client!.auth.signInWithPassword(
        email: address, password: password.text,
      );
    }
    if (mounted) password.clear();
  });

  Future<void> reset() => perform(() async {
    if (email.text.trim().isEmpty) {
      if (mounted) setState(() { message = 'Enter your email first.'; });
      return;
    }
    await account.client!.auth.resetPasswordForEmail(
      email.text.trim(), redirectTo: _redirect,
    );
    if (mounted) setState(() {
      message = 'If the account exists, check your email for a reset link.';
    });
  });

  Future<void> updatePassword() => perform(() async {
    if (password.text.length < 8) {
      if (mounted) setState(() { message = 'Use at least 8 characters.'; });
      return;
    }
    await account.client!.auth.updateUser(UserAttributes(password: password.text));
    if (mounted) password.clear();
    account.finishRecovery();
  });

  Widget passwordField() => TextField(
    controller: password, obscureText: hide, autocorrect: false,
    enableSuggestions: false, enabled: !busy,
    decoration: InputDecoration(
      labelText: account.recovery ? 'New password' : 'Password',
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        onPressed: () => setState(() => hide = !hide),
        tooltip: hide ? 'Show password' : 'Hide password',
        icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      final theme = Theme.of(context);
      final user = account.user;
      return Scaffold(
        appBar: AppBar(title: const Text('AlexLMP Account')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 20),
              Icon(Icons.graphic_eq_rounded, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('Your music. Your account.',
                textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text('AlexLMP sign-in is independent of YouTube Music and TIDAL. You can keep listening without an account.',
                textAlign: TextAlign.center),
              const SizedBox(height: 28),
              if (account.initializing)
                const Center(child: CircularProgressIndicator())
              else if (account.client == null)
                const Text('AlexLMP account service is not available in this build yet.',
                  textAlign: TextAlign.center)
              else if (account.recovery) ...[
                const Text('Choose a new password for your AlexLMP account.'),
                const SizedBox(height: 12),
                passwordField(),
                const SizedBox(height: 12),
                FilledButton(onPressed: busy ? null : updatePassword,
                  child: const Text('Update password')),
              ] else if (user != null) ...[
                const Icon(Icons.verified_user_outlined, size: 40),
                const SizedBox(height: 12),
                Text(user.email ?? 'Signed in', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                const AlexCloudTile(),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: busy || AlexCloudBackup.instance.busy ? null : () => perform(() async {
                  await account.client!.auth.signOut(scope: SignOutScope.local);
                  if (mounted) { email.clear(); password.clear(); }
                }), child: const Text('Sign out of AlexLMP')),
              ] else ...[
                OutlinedButton.icon(onPressed: busy ? null : google,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Continue with Google')),
                const SizedBox(height: 18),
                const Text('or use email', textAlign: TextAlign.center),
                const SizedBox(height: 18),
                TextField(controller: email, enabled: !busy,
                  keyboardType: TextInputType.emailAddress, autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email address',
                    border: OutlineInputBorder())),
                const SizedBox(height: 12),
                passwordField(),
                const SizedBox(height: 16),
                FilledButton(onPressed: busy ? null : submit,
                  child: Text(create ? 'Create AlexLMP account' : 'Sign in to AlexLMP')),
                TextButton(onPressed: busy ? null : () => setState(() {
                  create = !create; message = null;
                }), child: Text(create ? 'Already have an account? Sign in' : 'Create an account')),
                if (!create) TextButton(onPressed: busy ? null : reset,
                  child: const Text('Forgot password?')),
              ],
              if (busy) const LinearProgressIndicator(),
              if (account.notice != null || message != null) ...[
                const SizedBox(height: 16),
                Text(account.notice ?? message!, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 20),
              TextButton(onPressed: () => Navigator.of(context).pop(),
                child: Text(user == null ? 'Continue without an account' : 'Back to music')),
            ],
          ),
        ),
      );
    },
  );
}

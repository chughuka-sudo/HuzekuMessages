import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _serverUrl = TextEditingController(text: _defaultApiBaseUrl);
  bool _register = false;
  bool _busy = false;
  String? _error;
  String? _token;
  String? _authenticatedUsername;

  static const _defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _serverUrl.dispose();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString('server_url');
    final token = prefs.getString('session_token');
    if (savedUrl != null && savedUrl.isNotEmpty) {
      _serverUrl.text = savedUrl;
    }
    if (token == null || token.isEmpty) {
      if (mounted) setState(() {});
      return;
    }
    try {
      final result = await ApiClient(baseUrl: _serverUrl.text).me(token);
      if (!mounted) return;
      setState(() {
        _token = token;
        _authenticatedUsername =
            (result['user'] as Map<String, dynamic>)['username'] as String;
      });
    } on ApiException {
      await prefs.remove('session_token');
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not reconnect to the server.');
      }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server_url', _serverUrl.text.trim());
      final api = ApiClient(baseUrl: _serverUrl.text);
      final result = _register
          ? await api.register(
              username: _username.text.trim(),
              password: _password.text,
            )
          : await api.login(
              username: _username.text.trim(),
              password: _password.text,
            );
      final user = result['user'] as Map<String, dynamic>;
      final token = result['token'] as String;
      await prefs.setString('session_token', token);
      if (!mounted) return;
      setState(() {
        _token = token;
        _authenticatedUsername = user['username'] as String;
      });
    } on ApiException catch (error) {
      setState(() => _error = error.message);
    } catch (_) {
      setState(() => _error = 'Could not connect to the server.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_token');
    if (!mounted) return;
    setState(() {
      _token = null;
      _authenticatedUsername = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_token != null && _authenticatedUsername != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('HuzekuMessage'),
          actions: [
            TextButton(onPressed: _signOut, child: const Text('Sign out')),
          ],
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 32,
                child: Text(_authenticatedUsername![0].toUpperCase()),
              ),
              const SizedBox(height: 12),
              Text(
                _authenticatedUsername!,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('Account connected. Chat features are in development.'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'HuzekuMessage',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _serverUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'https://your-server.example',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _username,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _busy ? null : _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  )),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_register ? 'Create account' : 'Sign in'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _register = !_register),
                  child: Text(_register
                      ? 'Already have an account? Sign in'
                      : 'New here? Create account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

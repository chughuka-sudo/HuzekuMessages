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
  bool _checkingServer = false;
  String? _error;
  String? _serverStatus;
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
    if (mounted) setState(() {});
    if (_serverUrl.text.trim().isNotEmpty) {
      await _checkServer(showError: false);
    }
    if (token == null || token.isEmpty) {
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

  Future<void> _checkServer({bool showError = true}) async {
    setState(() {
      _checkingServer = true;
      _serverStatus = null;
      if (showError) _error = null;
    });
    final url = _serverUrl.text.trim();
    try {
      await ApiClient(baseUrl: url).checkHealth();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('server_url', url);
      if (mounted) setState(() => _serverStatus = 'Server is available.');
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _serverStatus = error.message;
          if (showError) _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _serverStatus = 'Could not reach this server.';
          if (showError) _error = 'Could not reach this server.';
        });
      }
    } finally {
      if (mounted) setState(() => _checkingServer = false);
    }
  }

  Future<void> _saveServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final url = _serverUrl.text.trim();
    if (url.isEmpty) {
      await prefs.remove('server_url');
    } else {
      await prefs.setString('server_url', url);
    }
    if (mounted) setState(() => _serverStatus = 'Server address saved.');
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
            IconButton(
              tooltip: 'Change server or sign out',
              onPressed: _signOut,
              icon: const Icon(Icons.settings),
            ),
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 32),
                const Text(
                  'HuzekuMessage',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 24),
                ExpansionTile(
                  key: const PageStorageKey('server-settings'),
                  initiallyExpanded: _serverUrl.text.trim().isEmpty,
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Server settings'),
                  subtitle: Text(
                    _serverStatus ??
                        (_serverUrl.text.trim().isEmpty
                            ? 'Server address is not configured'
                            : _serverUrl.text.trim()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  children: [
                    TextField(
                      controller: _serverUrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Server URL',
                        hintText: 'https://your-service.onrender.com',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() => _serverStatus = null),
                    ),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: _saveServerUrl,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save address'),
                        ),
                        TextButton.icon(
                          onPressed:
                              _checkingServer ? null : () => _checkServer(),
                          icon: _checkingServer
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.wifi_tethering),
                          label: const Text('Check connection'),
                        ),
                      ],
                    ),
                  ],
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

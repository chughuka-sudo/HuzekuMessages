import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/premium_motion.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;
  String? _token;
  Map<String, dynamic>? _user;

  static const _apiUrl = String.fromEnvironment('API_BASE_URL');

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<String> _baseUrl() async {
    if (_apiUrl.isNotEmpty) return _apiUrl;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('server_url') ?? '';
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('session_token');
    if (token == null || token.isEmpty) return;
    final baseUrl = await _baseUrl();
    if (baseUrl.isEmpty) return;
    try {
      final result = await ApiClient(baseUrl: baseUrl).me(token);
      if (!mounted) return;
      setState(() {
        _token = token;
        _user = result['user'] as Map<String, dynamic>;
      });
    } on ApiException {
      await prefs.remove('session_token');
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reconnect to the server.');
    }
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = ApiClient(baseUrl: await _baseUrl());
      final result = _register
          ? await api.register(
              username: _username.text.trim(),
              password: _password.text,
            )
          : await api.login(
              username: _username.text.trim(),
              password: _password.text,
            );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('session_token', result['token'] as String);
      if (!mounted) return;
      setState(() {
        _token = result['token'] as String;
        _user = result['user'] as Map<String, dynamic>;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not connect to the server.');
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
      _user = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_token != null && _user != null) {
      return MessengerShell(
        token: _token!,
        user: _user!,
        baseUrl: _baseUrl,
        onSignOut: _signOut,
      );
    }

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF11152A), Color(0xFF090B12), Color(0xFF17102B)],
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: PremiumSurface(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PremiumEntrance(
                        child: Container(
                          width: 72,
                          height: 72,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF8B80FF), Color(0xFF4E45D8)],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x665F56FF),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                          child: const Icon(Icons.forum_rounded, size: 38),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const PremiumEntrance(
                        delay: Duration(milliseconds: 80),
                        child: Text(
                          'HuzekuMessage',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 26),
                      PremiumEntrance(
                        delay: const Duration(milliseconds: 180),
                        child: TextField(
                          controller: _username,
                          autofillHints: const [AutofillHints.username],
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      PremiumEntrance(
                        delay: const Duration(milliseconds: 220),
                        child: TextField(
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            prefixIcon: Icon(Icons.lock_outline_rounded),
                          ),
                          onSubmitted: (_) => _busy ? null : _submit(),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: HuzekuMotion.normal,
                        switchInCurve: HuzekuMotion.enter,
                        child: _error == null
                            ? const SizedBox(height: 18)
                            : Padding(
                                key: ValueKey(_error),
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                      ),
                      PremiumEntrance(
                        delay: const Duration(milliseconds: 280),
                        child: FilledButton(
                          onPressed: _busy ? null : _submit,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(_register ? 'Create account' : 'Sign in'),
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _register = !_register),
                        child: AnimatedSwitcher(
                          duration: HuzekuMotion.fast,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: ScaleTransition(scale: animation, child: child)),
                          child: Text(
                            _register
                                ? 'Already have an account? Sign in'
                                : 'New here? Create account',
                            key: ValueKey(_register),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MessengerShell extends StatefulWidget {
  const MessengerShell({
    super.key,
    required this.token,
    required this.user,
    required this.baseUrl,
    required this.onSignOut,
  });

  final String token;
  final Map<String, dynamic> user;
  final Future<String> Function() baseUrl;
  final Future<void> Function() onSignOut;

  @override
  State<MessengerShell> createState() => _MessengerShellState();
}

class _MessengerShellState extends State<MessengerShell> {
  List<Map<String, dynamic>> _rooms = [];
  Map<String, dynamic>? _selectedRoom;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  Future<ApiClient> _api() async {
    return ApiClient(baseUrl: await widget.baseUrl());
  }

  Future<void> _loadRooms() async {
    setState(() => _loading = true);
    try {
      final api = await _api();
      final result = await api.listRooms(widget.token);
      if (!mounted) return;
      setState(() {
        _rooms = (result['rooms'] as List).cast<Map<String, dynamic>>();
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load rooms.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _createRoom() async {
    final name = TextEditingController();
    final password = TextEditingController();
    var maxMembers = 30;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: PremiumSurface(
            radius: 28,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Create room',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Room name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Participants'),
                    Expanded(
                      child: Slider(
                        value: maxMembers.toDouble(),
                        min: 2,
                        max: 30,
                        divisions: 28,
                        label: '$maxMembers',
                        onChanged: (value) =>
                            setSheetState(() => maxMembers = value.round()),
                      ),
                    ),
                    Text('$maxMembers'),
                  ],
                ),
                FilledButton(
                  onPressed: name.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(context, true),
                  child: const Text('Create'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true) {
      name.dispose();
      password.dispose();
      return;
    }
    try {
      final api = await _api();
      final result = await api.createRoom(
        widget.token,
        name: name.text.trim(),
        maxMembers: maxMembers,
        password: password.text,
      );
      await _loadRooms();
      if (mounted) {
        setState(() => _selectedRoom = result['room'] as Map<String, dynamic>);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      name.dispose();
      password.dispose();
    }
  }

  Future<void> _joinRoom() async {
    final code = TextEditingController();
    final password = TextEditingController();
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: PremiumSurface(
          radius: 28,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Join room',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: code,
                decoration: const InputDecoration(
                  labelText: 'Room code',
                  hintText: '8161#2',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (if required)',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: code.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('Join'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) {
      code.dispose();
      password.dispose();
      return;
    }
    try {
      final api = await _api();
      final result = await api.joinRoom(
        widget.token,
        roomCode: code.text.trim(),
        password: password.text,
      );
      await _loadRooms();
      if (mounted) {
        setState(() => _selectedRoom = result['room'] as Map<String, dynamic>);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      code.dispose();
      password.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 820;
    final username = widget.user['username'] as String;
    final roomList = RoomList(
      rooms: _rooms,
      loading: _loading,
      error: _error,
      selectedRoom: _selectedRoom,
      username: username,
      onSelect: (room) => setState(() => _selectedRoom = room),
      onCreate: _createRoom,
      onJoin: _joinRoom,
      onSignOut: widget.onSignOut,
    );
    final chat = _selectedRoom == null
        ? const EmptyChat()
        : ChatView(
            key: ValueKey(_selectedRoom!['id']),
            room: _selectedRoom!,
            token: widget.token,
            baseUrl: widget.baseUrl,
            onBack: () => setState(() => _selectedRoom = null),
          );

    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  SizedBox(width: 310, child: roomList),
                  const VerticalDivider(width: 1, color: Color(0x18FFFFFF)),
                  Expanded(child: chat),
                ],
              )
            : AnimatedSwitcher(
                duration: HuzekuMotion.normal,
                switchInCurve: HuzekuMotion.enter,
                child: _selectedRoom == null ? roomList : chat,
              ),
      ),
    );
  }
}

class RoomList extends StatelessWidget {
  const RoomList({
    super.key,
    required this.rooms,
    required this.loading,
    required this.error,
    required this.selectedRoom,
    required this.username,
    required this.onSelect,
    required this.onCreate,
    required this.onJoin,
    required this.onSignOut,
  });

  final List<Map<String, dynamic>> rooms;
  final bool loading;
  final String? error;
  final Map<String, dynamic>? selectedRoom;
  final String username;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0D1019),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            child: Row(
              children: [
                Hero(
                  tag: 'profile-$username',
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFF6258E8),
                    child: Text(
                      username.substring(0, 1).toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const Text(
                        'Online',
                        style: TextStyle(color: Color(0xFF79D8A3), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sign out',
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onCreate,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Create'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onJoin,
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Join'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (loading)
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (error != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(error!, textAlign: TextAlign.center),
                ),
              ),
            )
          else if (rooms.isEmpty)
            const Expanded(
              child: Center(
                child: Text(
                  'No rooms yet',
                  style: TextStyle(color: Color(0xFF9EA4B6)),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 18),
                itemCount: rooms.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final room = rooms[index];
                  final selected = selectedRoom?['id'] == room['id'];
                  return PremiumEntrance(
                    delay: Duration(milliseconds: 40 * index),
                    offset: const Offset(-18, 0),
                    child: AnimatedContainer(
                      duration: HuzekuMotion.fast,
                      curve: HuzekuMotion.enter,
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF252947)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF7168F5)
                              : Colors.transparent,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(15),
                            gradient: const LinearGradient(
                              colors: [Color(0xFF766BEE), Color(0xFF414A96)],
                            ),
                          ),
                          child: const Icon(Icons.forum_rounded),
                        ),
                        title: Text(
                          room['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          room['room_code'] as String,
                          style: const TextStyle(color: Color(0xFF9EA4B6)),
                        ),
                        onTap: () => onSelect(room),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyChat extends StatelessWidget {
  const EmptyChat({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10131E), Color(0xFF090B12)],
        ),
      ),
      child: const PremiumEntrance(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline_rounded, size: 64),
            SizedBox(height: 18),
            Text(
              'Choose a room',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatView extends StatefulWidget {
  const ChatView({
    super.key,
    required this.room,
    required this.token,
    required this.baseUrl,
    required this.onBack,
  });

  final Map<String, dynamic> room;
  final String token;
  final Future<String> Function() baseUrl;
  final VoidCallback onBack;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _messages = <Map<String, dynamic>>[];
  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  int _memberCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = ApiClient(baseUrl: await widget.baseUrl());
      final history = await api.messageHistory(
        widget.token,
        widget.room['id'] as int,
      );
      final members = await api.listMembers(
        widget.token,
        widget.room['id'] as int,
      );
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(
            (history['messages'] as List).cast<Map<String, dynamic>>(),
          );
        _memberCount = (members['members'] as List).length;
        _loading = false;
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
      await _connectSocket(api);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load messages.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _connectSocket(ApiClient api) async {
    try {
      final uri = api.websocketUri('/ws/rooms/${widget.room['id']}').replace(
            queryParameters: {'token': widget.token},
          );
      final socket = await WebSocket.connect(uri.toString());
      _socket = socket;
      _socketSubscription = socket.listen((event) {
        final data = jsonDecode(event as String) as Map<String, dynamic>;
        if (data['type'] != 'message') return;
        final message = data['message'] as Map<String, dynamic>;
        if (!mounted) return;
        setState(() => _messages.add(message));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: HuzekuMotion.normal,
              curve: HuzekuMotion.enter,
            );
          }
        });
      });
    } catch (_) {
      // REST history remains available if realtime transport is unavailable.
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    _messageController.clear();
    setState(() => _sending = true);
    try {
      final api = ApiClient(baseUrl: await widget.baseUrl());
      final result = await api.sendMessage(
        widget.token,
        widget.room['id'] as int,
        text,
      );
      if (!mounted) return;
      final message = result['message'] as Map<String, dynamic>;
      if (!_messages.any((item) => item['id'] == message['id'])) {
        setState(() => _messages.add(message));
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _socketSubscription?.cancel();
    _socket?.close();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final roomName = widget.room['name'] as String;
    return ColoredBox(
      color: const Color(0xFF090C14),
      child: Column(
        children: [
          Container(
            height: 72,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0x18FFFFFF))),
            ),
            child: Row(
              children: [
                if (MediaQuery.sizeOf(context).width < 820)
                  IconButton(
                    tooltip: 'Back',
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                Hero(
                  tag: 'room-${widget.room['id']}',
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF766BEE), Color(0xFF414A96)],
                      ),
                    ),
                    child: const Icon(Icons.forum_rounded),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: HuzekuMotion.fast,
                        child: Text(
                          '$_memberCount participants',
                          key: ValueKey(_memberCount),
                          style: const TextStyle(
                            color: Color(0xFF9EA4B6),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy room code',
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Room code: ${widget.room['room_code']}',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _messages.isEmpty
                    ? Center(child: Text(_error!))
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          final sender =
                              message['sender_name']?.toString() ?? 'Unknown';
                          final text = message['text']?.toString() ?? '';
                          return PremiumEntrance(
                            delay: Duration(
                              milliseconds: index < 8 ? index * 35 : 0,
                            ),
                            offset: const Offset(-18, 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                constraints:
                                    const BoxConstraints(maxWidth: 620),
                                margin: const EdgeInsets.symmetric(vertical: 5),
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  14,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF242944),
                                      Color(0xFF1A1E31),
                                    ],
                                  ),
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(18),
                                    topRight: Radius.circular(18),
                                    bottomLeft: Radius.circular(5),
                                    bottomRight: Radius.circular(18),
                                  ),
                                  border: Border.all(
                                    color: const Color(0x1AFFFFFF),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      sender,
                                      style: const TextStyle(
                                        color: Color(0xFFAFA8FF),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(text),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Write a message',
                        prefixIcon: Icon(Icons.edit_rounded),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedContainer(
                    duration: HuzekuMotion.fast,
                    curve: HuzekuMotion.enter,
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8B80FF), Color(0xFF4E45D8)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6258E8).withValues(alpha: 0.35),
                          blurRadius: 18,
                        ),
                      ],
                    ),
                    child: IconButton(
                      tooltip: 'Send',
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

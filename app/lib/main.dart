import 'package:flutter/material.dart';

import 'features/auth/auth_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HuzekuApp());
}

class HuzekuApp extends StatelessWidget {
  const HuzekuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HuzekuMessage',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
        ),
      ),
      home: const AuthScreen(),
    );
  }
}


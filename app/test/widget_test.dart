import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:huzeku_message/features/auth/auth_screen.dart';

void main() {
  testWidgets('auth screen offers account actions without a server URL field',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Server URL'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('New here? Create account'), findsOneWidget);
  });
}

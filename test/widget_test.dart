import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wageflow/features/auth/login_screen.dart';

void main() {
  testWidgets('Signed-out user can see sign-in and password recovery',
      (tester) async {
    await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: LoginScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsOneWidget);
    await tester.tap(find.text('Forgot password?'));
    await tester.pump();
    expect(find.text('Enter your email address first.'), findsOneWidget);
  });
}

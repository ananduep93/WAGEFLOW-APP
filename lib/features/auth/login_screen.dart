import '../../core/theme/flow_ui.dart';
import 'account_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'auth_provider.dart';
import 'signup_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      await ref.read(authServiceProvider).signIn(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
    } catch (e) {
      if (mounted) {
        String errorMsg = e.toString();
        if (errorMsg.contains('user-not-found')) {
          errorMsg = 'No user found for this email.';
        }
        if (errorMsg.contains('wrong-password')) {
          errorMsg = 'Incorrect password.';
        }
        if (errorMsg.contains('invalid-email')) {
          errorMsg = 'Invalid email format.';
        }
        if (errorMsg.contains('invalid-credential')) {
          errorMsg = 'Invalid email or password.'; // Added this line
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      await ref.read(authServiceProvider).signInWithGoogle();
    } catch (e) {
      if (mounted) {
        var message =
            'Google sign-in failed. Please try again or use your email.';
        if (e is GoogleSignInException) {
          if (e.description?.toLowerCase().contains('reauth') == true) {
            message =
                'Google needs to verify your account. Sign in to Google on this device and retry.';
          } else if (e.code == GoogleSignInExceptionCode.canceled) {
            message = 'Google sign-in did not finish. Try again or use email.';
          }
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your email address first.')));
      return;
    }
    setState(() => _isLoading = true);
    try {
      await ref.read(authServiceProvider).resetPassword(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'If the email is registered, check your inbox for a reset link.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not request a reset. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _visible = false;
  @override
  Widget build(BuildContext context) => AccountLayout(
      title: 'Welcome back',
      caption: 'Sign in to your Kooli account.',
      child: Form(
          key: _formKey,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.email_outlined)),
                validator: (s) => s == null || !s.contains('@')
                    ? 'Enter a valid email address'
                    : null),
            gap,
            TextFormField(
                controller: _passwordController,
                obscureText: !_visible,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                        tooltip: _visible ? 'Hide password' : 'Show password',
                        icon: Icon(_visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                        onPressed: () => setState(() => _visible = !_visible))),
                validator: (s) => s == null || s.length < 6
                    ? 'Password must be at least 6 characters'
                    : null),
            Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: _isLoading ? null : _resetPassword,
                    child: const Text('Forgot password?'))),
            ElevatedButton(
                onPressed: _isLoading ? null : _signIn,
                child: _isLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text('Sign In')),
            gap,
            Row(children: [
              const Expanded(child: Divider()),
              Text('   or   ', style: note()),
              const Expanded(child: Divider())
            ]),
            gap,
            OutlinedButton.icon(
                onPressed: _isLoading ? null : _signInWithGoogle,
                style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white, foregroundColor: ink),
                icon: const Icon(Icons.g_mobiledata,
                    color: Color(0xff3367d6), size: 34),
                label: const Text('Sign in with Google')),
            gap,
            Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text("Don't have an account?", style: note(14)),
                  TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const SignUpScreen())),
                      child: const Text('Sign Up'))
                ])
          ])));
}

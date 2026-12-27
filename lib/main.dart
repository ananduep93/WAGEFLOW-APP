import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_colors.dart';
import 'features/auth/login_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/auth/auth_provider.dart';
import 'core/providers/profile_provider.dart';
import 'features/onboarding/role_selection_screen.dart';
import 'models/worker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'firebase_options.dart';
import 'models/attendance.dart';
import 'models/payment.dart';

Future<void> initializeStorage() async {
  await Hive.initFlutter();
  void register<T>(TypeAdapter<T> adapter) {
    if (!Hive.isAdapterRegistered(adapter.typeId)) {
      Hive.registerAdapter<T>(adapter);
    }
  }

  register(WorkerAdapter());
  register(AttendanceStatusAdapter());
  register(AttendanceAdapter());
  register(PaymentMethodAdapter());
  register(PaymentAdapter());
  await Hive.openBox<Worker>('workers');
  await Hive.openBox<Attendance>('attendance');
  await Hive.openBox<Payment>('payments');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Initialize GoogleSignIn singleton for v7.x (only on supported platforms)
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    // The Google Services plugin supplies the web client for this Android build.
    await GoogleSignIn.instance.initialize();
  } else if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
    await GoogleSignIn.instance.initialize(
      serverClientId:
          '764936692612-t9umq2equm7t3rbg8tm2ta8q3nmggquh.apps.googleusercontent.com',
    );
  }

  await initializeStorage();
  runApp(
    const ProviderScope(
      child: WageFlowApp(),
    ),
  );
}

class WageFlowApp extends ConsumerWidget {
  const WageFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return MaterialApp(
      key: ValueKey(authState.value?.uid),
      title: 'WageFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: authState.when(
        data: (user) {
          if (user == null) {
            return const LoginScreen();
          }

          // User is logged in, now check for profile/role
          final profileAsync = ref.watch(userProfileProvider);
          return profileAsync.when(
            data: (profile) {
              if (profile == null) {
                return const RoleSelectionScreen();
              }
              return const DashboardScreen();
            },
            loading: () => const SplashScreen(),
            error: (e, stack) => Scaffold(
                body: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Could not load your profile.'),
              TextButton(
                  onPressed: () => ref.invalidate(userProfileProvider),
                  child: const Text('Retry')),
              TextButton(
                  onPressed: () => ref.read(authServiceProvider).signOut(),
                  child: const Text('Sign out')),
            ]))),
          );
        },
        loading: () => const SplashScreen(),
        error: (e, stack) =>
            Scaffold(body: Center(child: Text('Auth Error: $e'))),
      ),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 150,
            ),
            const SizedBox(height: 24),
            Text(
              'WageFlow',
              style: GoogleFonts.outfit(
                fontSize: 40,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 24),
            const Text('Loading your workspace...',
                style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

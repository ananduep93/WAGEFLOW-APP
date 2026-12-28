import '../../core/theme/flow_ui.dart';
import '../auth/account_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/app_user.dart';
import '../auth/auth_provider.dart';
import '../../core/providers/profile_provider.dart';

class RoleSelectionScreen extends ConsumerStatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  ConsumerState<RoleSelectionScreen> createState() =>
      _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends ConsumerState<RoleSelectionScreen> {
  bool _isLoading = false;

  Future<void> _selectRole(UserRole role) async {
    setState(() => _isLoading = true);
    try {
      final authService = ref.read(authServiceProvider);
      final currentUser = authService.currentUser;

      if (currentUser != null) {
        final appUser = AppUser(
          uid: currentUser.uid,
          name: currentUser.displayName ?? 'User',
          email: currentUser.email ?? '',
          role: role,
        );

        await authService.createUserProfile(appUser);

        // Refresh the profile provider to update the UI
        ref.invalidate(userProfileProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error saving role: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountLayout(
      title: 'Choose your role',
      caption: 'How will you use Kooli?',
      child: Column(children: [
        for (final r in [
          (
            UserRole.owner,
            'Business owner',
            'Manage your sites, team, attendance and payments.',
            Icons.business_center_outlined
          ),
          (
            UserRole.worker,
            'Worker',
            'Check your wages and attendance or request an advance.',
            Icons.person_outline
          )
        ]) ...[
          FlowGroup([
            FlowRow(
                leading:
                    Glyph(r.$4, tone: r.$1 == UserRole.owner ? 0 : 1, size: 50),
                title: r.$2,
                subtitle: r.$3,
                onTap: _isLoading ? null : () => _selectRole(r.$1))
          ]),
          gap
        ],
        if (_isLoading) const LinearProgressIndicator()
      ]));
}

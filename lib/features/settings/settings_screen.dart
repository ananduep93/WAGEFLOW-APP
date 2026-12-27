import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/profile_provider.dart';
import '../../core/providers/firebase_provider.dart';
import '../auth/auth_provider.dart';
import '../../models/app_user.dart';
import 'privacy_policy_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _businessNameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(userProfileProvider).value?.role == UserRole.owner) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _ownerNameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile =
          await ref.read(firebaseServiceProvider).getBusinessProfile().first;
      if (mounted && profile != null) {
        _businessNameController.text = profile['businessName'] ?? '';
        _ownerNameController.text = profile['ownerName'] ?? '';
        _phoneController.text = profile['phone'] ?? '';
        _addressController.text = profile['address'] ?? '';
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load business profile.')));
      }
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);
    try {
      await ref.read(firebaseServiceProvider).updateBusinessProfile({
        'businessName': _businessNameController.text,
        'address': _addressController.text,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Profile updated!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showDeleteAccountConfirmation() async {
    final auth = ref.read(authServiceProvider);
    final owner = ref.read(userProfileProvider).value?.role == UserRole.owner;
    var password = '';
    var busy = false;
    String? error;
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => StatefulBuilder(
            builder: (context, refresh) => PopScope(
                canPop: !busy,
                child: AlertDialog(
                  scrollable: true,
                  title: const Text('Permanently delete account?'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(owner
                        ? 'This removes your sign-in, business, workers, sites, attendance, payments and advance requests. This cannot be undone.'
                        : 'This removes your sign-in and profile. Your employers keep their payroll records.'),
                    if (auth.usesPassword)
                      TextField(
                          obscureText: true,
                          enabled: !busy,
                          onChanged: (v) => password = v,
                          decoration: const InputDecoration(
                              labelText: 'Current password')),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    if (busy) const LinearProgressIndicator(),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: busy ? null : () => Navigator.pop(dialog),
                        child: const Text('Cancel')),
                    TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                refresh(() {
                                  busy = true;
                                  error = null;
                                });
                                var verified = false;
                                try {
                                  await auth.verifyIdentity(password);
                                  verified = true;
                                  await auth.deleteAccount();
                                  if (dialog.mounted) Navigator.pop(dialog);
                                } catch (_) {
                                  if (dialog.mounted) {
                                    refresh(() {
                                      busy = false;
                                      error = verified
                                          ? 'Deletion incomplete. Some records may already be removed. Reconnect and retry.'
                                          : 'Could not verify your identity. Please try again.';
                                    });
                                  }
                                }
                              },
                        child: const Text('Delete permanently',
                            style: TextStyle(color: Colors.red))),
                  ],
                ))));
  }

  void _showLogoutConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text(
            'Are you sure you want to log out of your WageFlow account?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await ref.read(authServiceProvider).signOut();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userProfile = ref.watch(userProfileProvider);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildProfileSection(userProfile),
            const Divider(height: 48),

            // Only show Business Profile if the user is an OWNER
            userProfile.when(
              data: (profile) => profile?.role == UserRole.owner
                  ? _buildBusinessSection()
                  : const SizedBox.shrink(),
              loading: () => const SizedBox.shrink(),
              error: (e, s) => const SizedBox.shrink(),
            ),

            const SizedBox(height: 24),
            ListTile(
              leading:
                  const Icon(Icons.privacy_tip_outlined, color: Colors.blue),
              title: const Text('Privacy Policy'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const PrivacyPolicyScreen()));
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.description_outlined, color: Colors.blue),
              title: const Text('Terms of Service'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () {
                HapticFeedback.lightImpact();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Terms of Service coming soon.')));
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_forever_outlined, color: Colors.red),
              title: const Text('Delete Account',
                  style: TextStyle(color: Colors.red)),
              trailing:
                  const Icon(Icons.chevron_right, size: 18, color: Colors.red),
              onTap: () {
                HapticFeedback.mediumImpact();
                _showDeleteAccountConfirmation();
              },
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  _showLogoutConfirmation();
                },
                icon: const Icon(Icons.logout, color: Colors.red),
                label:
                    const Text('Logout', style: TextStyle(color: Colors.red)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 40),
            Center(
              child: Text(
                'WageFlow Pro v1.0.0',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileSection(AsyncValue<AppUser?> userProfile) {
    return userProfile.when(
      data: (user) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Your Profile',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          _buildInfoRow(
              Icons.person_outline, 'Name', user?.name ?? 'Loading...'),
          const SizedBox(height: 12),
          _buildInfoRow(
              Icons.email_outlined, 'Email', user?.email ?? 'Loading...'),
          const SizedBox(height: 12),
          _buildInfoRow(Icons.badge_outlined, 'Role',
              user?.role.name.toUpperCase() ?? 'Loading...'),
        ],
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Text('Error loading profile: $e'),
    );
  }

  Widget _buildBusinessSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Business Settings',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('This info appears on shared summaries.',
            style: TextStyle(color: Colors.grey)),
        const SizedBox(height: 24),
        _buildTextField(
            'Business Name', _businessNameController, Icons.business),
        const SizedBox(height: 16),
        _buildTextField(
            'Business Address', _addressController, Icons.location_on_outlined,
            maxLines: 2),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSaving ? null : _saveProfile,
            child: _isSaving
                ? const CircularProgressIndicator()
                : const Text('Update Business Info'),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, color: Colors.grey, size: 20),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
            Text(value,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
          ],
        ),
      ],
    );
  }

  Widget _buildTextField(
      String label, TextEditingController controller, IconData icon,
      {int maxLines = 1}) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

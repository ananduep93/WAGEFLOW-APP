import '../../core/services/app_updates.dart';
import '../../core/theme/flow_ui.dart';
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
            'Are you sure you want to log out of your Kooli account?'),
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
    final user = ref.watch(userProfileProvider).value;
    if (user == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: gutter, children: [
      const PageIntro('Settings', ''),
      FlowGroup([
        FlowRow(
            leading: FaceTile(user.name, size: 50, owner: true),
            title: user.name,
            subtitle: user.email,
            trailing: Flag(user.role == UserRole.owner ? 'Owner' : 'Worker'))
      ]),
      if (user.role == UserRole.owner) ...[
        const Section('Business details'),
        Panel(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              TextField(
                  controller: _businessNameController,
                  decoration: const InputDecoration(
                      labelText: 'Business name',
                      prefixIcon: Icon(Icons.business_outlined))),
              gap,
              TextField(
                  controller: _addressController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'Address',
                      prefixIcon: Icon(Icons.location_on_outlined))),
              gap,
              ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  child: Text(_isSaving ? 'Saving…' : 'Save changes'))
            ]))
      ],
      const Section('App & account'),
      FlowGroup([
        if (UpdateGate.android)
          FlowRow(
              leading: const Glyph(Icons.system_update_rounded, tone: 1),
              title: 'Check for updates',
              subtitle: 'Automatic updates on unmetered networks',
              onTap: () => UpdateGate.check(context)),
        FlowRow(
            leading: const Glyph(Icons.privacy_tip_outlined),
            title: 'Privacy Policy',
            subtitle: '',
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const PrivacyPolicyScreen()))),
        const FlowRow(
            leading: Glyph(Icons.description_outlined, tone: 1),
            title: 'Terms of Service',
            subtitle: 'Coming soon'),
        FlowRow(
            leading: const Glyph(Icons.logout, tone: 3),
            title: 'Logout',
            subtitle: '',
            onTap: () {
              HapticFeedback.lightImpact();
              _showLogoutConfirmation();
            })
      ]),
      gap,
      TextButton.icon(
          onPressed: _showDeleteAccountConfirmation,
          style: TextButton.styleFrom(foregroundColor: rose),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete account'))
    ]);
  }
}

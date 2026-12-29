import '../../core/theme/flow_ui.dart';
import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kooli Privacy Policy', style: face(24, color: teal)),
            const SizedBox(height: 8),
            const Text('Effective Date: April 30, 2026',
                style: TextStyle(color: muted)),
            const Divider(height: 32),
            _buildSection('1. Introduction',
                'Kooli ("we", "us", or "our") is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and safeguard your information when you use our mobile application.'),
            _buildSection(
                '2. Information We Collect',
                'We collect personal information that you provide to us, including:\n'
                    '• Business owner name and email address.\n'
                    '• Worker names, phone numbers, and daily wage rates.\n'
                    '• Attendance records and payment history.\n'
                    '• Project details, material purchases, costs and optional notes.'),
            _buildSection(
                '3. How We Use Your Information',
                'The information we collect is used solely for the purpose of construction management, including:\n'
                    '• Tracking labor attendance and calculating wages.\n'
                    '• Facilitating payment records and financial reporting.\n'
                    '• Sending notifications via WhatsApp (with your consent).'),
            _buildSection('4. Data Security',
                'We use industry-standard encryption and Firebase security protocols to protect your data. However, no method of transmission over the internet is 100% secure.'),
            _buildSection('5. Account Deletion',
                'In Settings you can delete your sign-in and profile. Deleting an owner account also removes its business and payroll records. When a worker deletes their account, employers retain their own payroll records.'),
            _buildSection('6. Contact Us',
                'If you have any questions about this Privacy Policy, please contact us at: support@wageflowpro.com'),
            const SizedBox(height: 40),
            Center(
              child: Text(
                '© 2026 Kooli. All rights reserved.',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(content,
              style: const TextStyle(fontSize: 14, color: ink, height: 1.5)),
        ],
      )),
    );
  }
}

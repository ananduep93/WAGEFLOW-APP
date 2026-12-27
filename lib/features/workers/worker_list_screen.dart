import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/worker.dart';
import '../../core/constants/app_colors.dart';
import 'worker_detail_screen.dart';

class WorkerListScreen extends ConsumerWidget {
  final bool embedded;
  const WorkerListScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workersAsync = ref.watch(workersStreamProvider);

    return Scaffold(
      appBar: embedded
          ? null
          : AppBar(
              title: const Text('Workers',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
      body: workersAsync.when(
        data: (workers) => workers.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.group_outlined,
                        size: 80, color: Colors.grey.shade300),
                    const SizedBox(height: 16),
                    const Text('No workers found. Add your first worker!',
                        style: TextStyle(color: Colors.grey)),
                  ],
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: workers.length,
                itemBuilder: (context, index) {
                  final worker = workers[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      leading: CircleAvatar(
                        radius: 25,
                        backgroundColor:
                            AppColors.primary.withValues(alpha: 0.1),
                        child: Text(
                          worker.name.trim().isEmpty
                              ? '?'
                              : worker.name
                                  .trim()
                                  .characters
                                  .first
                                  .toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Flexible(
                              child: Text(
                            worker.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 18),
                          )),
                          const SizedBox(width: 8),
                          if (worker.rating > 0)
                            Row(
                              children: [
                                const Icon(Icons.star,
                                    color: Colors.amber, size: 16),
                                Text(worker.rating.toStringAsFixed(1),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                        ],
                      ),
                      subtitle: Text(
                        '${worker.phone ?? "No phone"} • ₹${worker.wageRate}/day',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                WorkerDetailScreen(worker: worker),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddWorkerDialog(context, ref),
        child: const Icon(Icons.person_add),
      ),
    );
  }

  void _showAddWorkerDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final emailController = TextEditingController(); // Added email controller
    final wageController = TextEditingController();

    String? error;
    var saving = false;
    final id = const Uuid().v4();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StatefulBuilder(
          builder: (context, refresh) => SingleChildScrollView(
                  child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                  left: 24,
                  right: 24,
                  top: 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add New Worker',
                      style:
                          TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: emailController,
                      decoration: const InputDecoration(
                        labelText: 'Worker Email (Mandatory)',
                        hintText: 'Used to link their worker account',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: phoneController,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (Optional)',
                        hintText: 'For WhatsApp alerts',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: wageController,
                      decoration: const InputDecoration(
                        labelText: 'Wage Per Day (₹)',
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 32),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    ElevatedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (saving) return;
                              final wage = positiveAmount(wageController.text);
                              final email =
                                  emailController.text.trim().toLowerCase();
                              if (nameController.text.trim().isEmpty ||
                                  !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                      .hasMatch(email) ||
                                  wage == null) {
                                refresh(() => error =
                                    'Enter a name, valid email and positive wage.');
                                return;
                              }
                              if (ref.read(workersStreamProvider).value?.any(
                                      (w) => w.email.toLowerCase() == email) ==
                                  true) {
                                refresh(() => error =
                                    'This worker is already on your team.');
                                return;
                              }
                              refresh(() => saving = true);
                              try {
                                final worker = Worker(
                                  id: id,
                                  name: nameController.text.trim(),
                                  phone: phoneController.text.trim().isEmpty
                                      ? null
                                      : phoneController.text.trim(),
                                  email: email,
                                  wageRate: wage,
                                );
                                await ref
                                    .read(firebaseServiceProvider)
                                    .addWorker(worker);
                                if (context.mounted) Navigator.pop(context);
                              } catch (_) {
                                if (context.mounted) {
                                  refresh(() {
                                    saving = false;
                                    error = 'Cannot save worker. Try again.';
                                  });
                                }
                              }
                            },
                      child: const Text('Save Worker'),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ))),
    );
  }
}

import '../../core/theme/flow_ui.dart';
import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/worker.dart';
import 'worker_detail_screen.dart';

class WorkerListScreen extends ConsumerStatefulWidget {
  final bool embedded;
  const WorkerListScreen({super.key, this.embedded = false});
  @override
  ConsumerState<WorkerListScreen> createState() => _WorkerListScreenState();
}

class _WorkerListScreenState extends ConsumerState<WorkerListScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(workersStreamProvider);

    return Scaffold(
        appBar: widget.embedded ? null : AppBar(),
        body: data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Unable to load workers. $e')),
            data: (items) {
              final visible = items
                  .where((w) => '${w.name} ${w.phone ?? ""}'
                      .toLowerCase()
                      .contains(query))
                  .toList()
                ..sort((a, b) =>
                    a.name.toLowerCase().compareTo(b.name.toLowerCase()));
              return ListView.builder(
                  padding: gutter,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Column(children: [
                        PageIntro('Workers',
                            '${items.length} worker${items.length == 1 ? "" : "s"} on your team',
                            trailing: ElevatedButton.icon(
                                onPressed: () => showAddWorker(context, ref),
                                icon: const Icon(Icons.add),
                                label: const Text('Add worker'))),
                        if (items.isNotEmpty) ...[
                          TextField(
                              onChanged: (s) => setState(
                                  () => query = s.trim().toLowerCase()),
                              decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.search_rounded),
                                  hintText: 'Search by name or phone')),
                          gap
                        ]
                      ]);
                    }
                    if (visible.isEmpty) {
                      return items.isEmpty
                          ? const EmptyPanel(
                              Icons.group_outlined,
                              'No workers yet',
                              'Add your first worker to start tracking wages.')
                          : const EmptyPanel(Icons.search_off, 'No matches',
                              'Try a different search.');
                    }
                    final w = visible[i - 1];
                    return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FlowGroup([
                          FlowRow(
                              leading: FaceTile(w.name, size: 48),
                              title: w.name,
                              subtitle: w.phone ?? w.email,
                              trailing: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('${money(w.wageRate)}/day',
                                        style: face(14, color: teal)),
                                    if (w.rating > 0)
                                      Text('★ ${w.rating.toStringAsFixed(1)}',
                                          style: note(13, amber))
                                  ]),
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          WorkerDetailScreen(worker: w))))
                        ]));
                  });
            }));
  }
}

void showAddWorker(BuildContext context, WidgetRef ref) {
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
                top: 4,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'New worker',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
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
                      labelText: 'Worker email',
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

import '../../core/site_costs.dart';
import '../../core/theme/flow_ui.dart';
import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/project.dart';
import 'project_detail_screen.dart';

final projectsStreamProvider = StreamProvider.autoDispose<List<Project>>((ref) {
  return ref.watch(firebaseServiceProvider).getProjects();
});

class ProjectListScreen extends ConsumerStatefulWidget {
  const ProjectListScreen({super.key});
  @override
  ConsumerState<ProjectListScreen> createState() => _ProjectListScreenState();
}

class _ProjectListScreenState extends ConsumerState<ProjectListScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(projectsStreamProvider);
    final costs = ref.watch(siteCostsProvider);
    final team = ref.watch(workersStreamProvider).value;
    return Scaffold(
        body: data.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Unable to load sites. $e')),
            data: (items) {
              final visible = items
                  .where((w) =>
                      '${w.name} ${w.location}'.toLowerCase().contains(query))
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
                        PageIntro('Sites',
                            '${items.length} site${items.length == 1 ? "" : "s"}',
                            trailing: ElevatedButton.icon(
                                onPressed: () =>
                                    _showAddProjectDialog(context, ref),
                                icon: const Icon(Icons.add),
                                label: const Text('Add site'))),
                        if (items.isNotEmpty) ...[
                          TextField(
                              onChanged: (s) => setState(
                                  () => query = s.trim().toLowerCase()),
                              decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.search_rounded),
                                  hintText: 'Search by site or location')),
                          gap
                        ]
                      ]);
                    }
                    if (visible.isEmpty) {
                      return items.isEmpty
                          ? const EmptyPanel(
                              Icons.apartment_rounded,
                              'No sites yet',
                              'Add a site to track its team and labour costs.')
                          : const EmptyPanel(Icons.search_off, 'No matches',
                              'Try a different search.');
                    }
                    final w = visible[i - 1];
                    final totals = costs.value?[w.id] ?? const SiteCosts();
                    final profit = totals.profit(w);
                    return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Panel(
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        ProjectDetailScreen(project: w))),
                            child: Column(children: [
                              Row(children: [
                                Glyph(Icons.apartment_rounded,
                                    tone: (i - 1) % 4, size: 48),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(w.name, style: face(18)),
                                      const SizedBox(height: 4),
                                      Text(
                                          w.location.isEmpty
                                              ? 'Location not set'
                                              : w.location,
                                          style: note())
                                    ])),
                                const Icon(Icons.chevron_right_rounded,
                                    color: muted)
                              ]),
                              gap,
                              const Divider(),
                              gap,
                              Row(children: [
                                const Icon(Icons.people_outline,
                                    size: 19, color: muted),
                                const SizedBox(width: 5),
                                Expanded(
                                    child: Text(
                                        'Team of ${team?.where((p) => p.projectId == w.id).length ?? "…"}',
                                        style: note())),
                                Flexible(
                                    child: Text(
                                        w.contractAmount == null
                                            ? 'No contract set'
                                            : '${money(w.contractAmount!)} contract',
                                        style: face(14, color: teal),
                                        textAlign: TextAlign.right))
                              ]),
                              const SizedBox(height: 12),
                              if (costs.hasError)
                                Text('Costs unavailable', style: note(13, rose))
                              else if (!costs.hasValue)
                                const LinearProgressIndicator()
                              else
                                Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.spaceBetween,
                                    children: [
                                      Flag(
                                          'Materials ${money(totals.materials)}',
                                          color: tones[1]),
                                      Flag(
                                          profit == null
                                              ? 'Costs ${money(totals.total)}'
                                              : 'Est. ${profit < 0 ? "loss" : "profit"} ${money(profit.abs())}',
                                          color: profit != null && profit < 0
                                              ? rose
                                              : teal),
                                      if (totals.needsReview)
                                        const Flag('Review attendance',
                                            color: amber)
                                    ])
                            ])));
                  });
            }));
  }

  void _showAddProjectDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    final locationController = TextEditingController();
    final amountController = TextEditingController();

    String? error;
    var saving = false;
    final id = const Uuid().v4();
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
                title: const Text('New site'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (error != null)
                        Text(error!, style: const TextStyle(color: Colors.red)),
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Site Name',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: locationController,
                        decoration: const InputDecoration(
                          labelText: 'Location',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: amountController,
                        decoration: const InputDecoration(
                          labelText: 'Contract (₹), optional',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (saving) return;
                            final raw = amountController.text.trim();
                            final amount = positiveAmount(raw);
                            if (nameController.text.trim().isEmpty ||
                                (raw.isNotEmpty && amount == null)) {
                              refresh(() => error =
                                  'Enter a site name and a positive amount or leave it blank.');
                              return;
                            }
                            refresh(() => saving = true);
                            try {
                              final project = Project(
                                id: id,
                                name: nameController.text.trim(),
                                location: locationController.text.trim(),
                                contractAmount: amount,
                                businessId: '', // Set by service
                                createdAt: DateTime.now(),
                              );
                              await ref
                                  .read(firebaseServiceProvider)
                                  .addProject(project);
                              if (context.mounted) Navigator.pop(context);
                            } catch (_) {
                              if (context.mounted) {
                                refresh(() {
                                  saving = false;
                                  error = 'Unable to save site.';
                                });
                              }
                            }
                          },
                    child: const Text('Create Site'),
                  ),
                ],
              )),
    );
  }
}

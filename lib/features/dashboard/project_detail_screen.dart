import '../../core/theme/flow_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/payroll.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/project.dart';

class ProjectDetailScreen extends ConsumerWidget {
  final Project project;
  const ProjectDetailScreen({super.key, required this.project});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendanceAsync = ref.watch(allAttendanceStreamProvider);
    final paymentsAsync = ref.watch(allPaymentsStreamProvider);

    return Scaffold(
        appBar: AppBar(title: Text(project.name)),
        body: attendanceAsync.when(
            data: (allAttendance) {
              return paymentsAsync.when(
                  data: (allPayments) {
                    final projectAttendance = allAttendance
                        .where((a) => a.projectId == project.id)
                        .toList();
                    final projectPayments = allPayments
                        .where((p) => p.projectId == project.id)
                        .toList();

                    final totalEarnedByWorkers = projectAttendance.fold(
                        0.0, (sum, a) => sum + a.calculatedWage);
                    final totalPaidToWorkers =
                        projectPayments.fold(0.0, (sum, p) => sum + p.amount);
                    final hasContract = project.contractAmount != null &&
                        project.contractAmount! > 0;
                    final profit =
                        (project.contractAmount ?? 0) - totalEarnedByWorkers;

                    final workersAsync = ref.watch(workersStreamProvider);

                    return ListView(padding: gutter, children: [
                      if (project.location.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(project.location, style: note(15))),
                      SummaryCard(
                          title: hasContract
                              ? 'Contract less labour'
                              : 'Labour cost',
                          value: money(
                              hasContract ? profit : totalEarnedByWorkers),
                          leftLabel: 'Wages earned',
                          leftValue: money(totalEarnedByWorkers),
                          rightLabel: 'Payments',
                          rightValue: money(totalPaidToWorkers)),
                      if (hasContract) ...[
                        const Section('Contract'),
                        Panel(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(money(project.contractAmount!),
                                  style: face(22)),
                              gap,
                              LinearProgressIndicator(
                                  value: (totalEarnedByWorkers /
                                          project.contractAmount!)
                                      .clamp(0, 1),
                                  borderRadius: BorderRadius.circular(8),
                                  minHeight: 8,
                                  backgroundColor: line,
                                  color: profit < 0 ? rose : teal),
                              const SizedBox(height: 10),
                              Text(
                                  '${(100 * totalEarnedByWorkers / project.contractAmount!).toStringAsFixed(1)}% spent on labour',
                                  style: note())
                            ]))
                      ],
                      Section('Site team',
                          action: TextButton.icon(
                              onPressed: () =>
                                  _showAssignWorkerDialog(context, ref),
                              icon: const Icon(Icons.person_add_alt_1_outlined),
                              label: const Text('Assign worker'))),
                      workersAsync.when(
                          data: (list) {
                            final team =
                                list.where((w) => w.projectId == project.id);
                            if (team.isEmpty) {
                              return const EmptyPanel(
                                  Icons.group_outlined,
                                  'No workers assigned',
                                  'Assign workers to track their work here.');
                            }
                            return FlowGroup([
                              for (final w in team)
                                FlowRow(
                                    leading: FaceTile(w.name),
                                    title: w.name,
                                    subtitle: w.phone ?? w.email,
                                    trailing: IconButton(
                                        tooltip: 'Remove from site',
                                        icon: const Icon(
                                            Icons.person_remove_outlined,
                                            color: rose),
                                        onPressed: () async {
                                          final confirmed = await showDialog<
                                                  bool>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                      title: Text(
                                                          'Remove ${w.name} from this site?'),
                                                      actions: [
                                                        TextButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                    ctx),
                                                            child: const Text(
                                                                'Cancel')),
                                                        TextButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                    ctx, true),
                                                            child: const Text(
                                                                'Remove'))
                                                      ]));
                                          if (confirmed == true &&
                                              context.mounted) {
                                            await ref
                                                .read(firebaseServiceProvider)
                                                .assignWorkerToProject(
                                                    w.id, null);
                                          }
                                        }))
                            ]);
                          },
                          loading: () => const LinearProgressIndicator(),
                          error: (e, _) => Text('$e'))
                    ]);
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('$e')));
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e'))));
  }

  void _showAssignWorkerDialog(BuildContext context, WidgetRef ref) {
    final workersAsync = ref.read(workersStreamProvider);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Assign Worker to Site'),
        content: SizedBox(
          width: double.maxFinite,
          child: workersAsync.when(
            data: (workers) {
              final unassignedWorkers = workers
                  .where(
                      (w) => w.projectId == null || w.projectId != project.id)
                  .toList();
              if (unassignedWorkers.isEmpty) {
                return const Text('No other workers available to assign.');
              }

              return ListView.builder(
                shrinkWrap: true,
                itemCount: unassignedWorkers.length,
                itemBuilder: (context, index) {
                  final worker = unassignedWorkers[index];
                  return ListTile(
                    leading: CircleAvatar(
                        child: Text(worker.name.trim().isEmpty
                            ? '?'
                            : worker.name.trim().characters.first)),
                    title: Text(worker.name),
                    subtitle: Text(worker.projectId != null
                        ? 'Currently at another site'
                        : 'Available'),
                    onTap: () {
                      ref
                          .read(firebaseServiceProvider)
                          .assignWorkerToProject(worker.id, project.id);
                      Navigator.pop(context);
                    },
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, s) => Text('Error: $e'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'))
        ],
      ),
    );
  }
}

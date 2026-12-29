import 'package:intl/intl.dart';
import '../../core/site_costs.dart';
import '../../models/material_expense.dart';
import 'expense_editor.dart';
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
    final sites = ref.watch(allProjectsStreamProvider);
    final site =
        sites.value?.where((s) => s.id == project.id).firstOrNull ?? project;
    final costs = ref.watch(siteCostsProvider);
    final payments = ref.watch(allPaymentsStreamProvider);
    final workersAsync = ref.watch(workersStreamProvider);
    final expenses = ref
            .watch(materialExpensesProvider)
            .value
            ?.where((e) => e.projectId == site.id)
            .toList() ??
        [];
    final paid = payments.value
        ?.where((p) => p.projectId == site.id)
        .fold<double>(0, (sum, p) => sum + p.amount);

    return Scaffold(
        appBar: AppBar(title: Text(site.name)),
        body: ListView(padding: gutter, children: [
          if (site.location.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(site.location, style: note(15))),
          if (sites.hasError || costs.hasError)
            Panel(
                child: Column(children: [
              const Text('Could not load site costs.'),
              TextButton.icon(
                  onPressed: () {
                    ref.invalidate(materialExpensesProvider);
                    ref.invalidate(allProjectsStreamProvider);
                    ref.invalidate(allAttendanceStreamProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'))
            ]))
          else if (!sites.hasValue || !costs.hasValue)
            const LinearProgressIndicator()
          else if (!sites.requireValue.any((s) => s.id == site.id))
            const Text('This site is no longer available.')
          else ...[
            _CostSummary(
                site: site,
                costs: costs.requireValue[site.id] ?? const SiteCosts(),
                paid: paid),
            Section('Materials',
                action: TextButton.icon(
                    onPressed: () => editSiteCost(context, site),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add expense'))),
            if (expenses.isEmpty)
              Panel(
                  onTap: () => editSiteCost(context, site),
                  child: Row(children: [
                    const Glyph(Icons.inventory_2_outlined, tone: 2),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('No purchases yet', style: face(16)),
                          Text(
                              'Add a bill for cement, steel or other materials.',
                              style: note())
                        ])),
                    const Icon(Icons.chevron_right, color: muted)
                  ]))
            else ...[
              FlowGroup(
                  [for (final e in expenses.take(3)) _ExpenseRow(site, e)]),
              if (expenses.length > 3)
                TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => _PurchaseHistory(site))),
                    child: Text('View all ${expenses.length} expenses'))
            ],
          ],
          Section('Site team',
              action: TextButton.icon(
                  onPressed: () => _showAssignWorkerDialog(context, ref),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Assign worker'))),
          workersAsync.when(
              data: (list) {
                final team = list.where((w) => w.projectId == project.id);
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
                            icon: const Icon(Icons.person_remove_outlined,
                                color: rose),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                          title: Text(
                                              'Remove ${w.name} from this site?'),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: const Text('Cancel')),
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child: const Text('Remove'))
                                          ]));
                              if (confirmed == true && context.mounted) {
                                await ref
                                    .read(firebaseServiceProvider)
                                    .assignWorkerToProject(w.id, null);
                              }
                            }))
                ]);
              },
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'))
        ]));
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

class _CostSummary extends StatelessWidget {
  final Project site;
  final SiteCosts costs;
  final double? paid;
  const _CostSummary(
      {required this.site, required this.costs, required this.paid});

  @override
  Widget build(BuildContext context) {
    final profit = costs.profit(site);
    final loss = profit != null && profit < 0;
    final ratio = profit == null ? null : costs.total / site.contractAmount!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SummaryCard(
          title: profit == null
              ? 'Total site cost'
              : loss
                  ? 'Estimated loss'
                  : 'Estimated profit',
          value: money(profit?.abs() ?? costs.total),
          leftLabel: 'Labour earned',
          leftValue: money(costs.labour),
          rightLabel: 'Materials',
          rightValue: money(costs.materials)),
      if (costs.needsReview) ...[
        gap,
        Text('Provisional totals. Review conflicting attendance for this site.',
            style: note(14, amber))
      ],
      gap,
      Panel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Contract', style: face(16))),
          Flexible(
              child: Text(
                  profit == null ? 'Not set' : money(site.contractAmount!),
                  style: face(16),
                  textAlign: TextAlign.end)),
          IconButton(
              tooltip: 'Edit contract',
              onPressed: () => editSiteCost(context, site, contract: true),
              icon: const Icon(Icons.edit_outlined, size: 20, color: teal))
        ]),
        if (ratio != null) ...[
          LinearProgressIndicator(
              value: ratio.clamp(0, 1),
              borderRadius: BorderRadius.circular(8),
              minHeight: 8,
              backgroundColor: line,
              color: loss ? rose : teal),
          const SizedBox(height: 10),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              runSpacing: 6,
              children: [
                Text('Costs  ${money(costs.total)}', style: face(14)),
                Text('${(ratio * 100).toStringAsFixed(1)}% of contract',
                    style: face(14, color: loss ? rose : teal))
              ]),
          const SizedBox(height: 8),
          Text(
              'Estimate based on the contract less earned wages and materials recorded so far.',
              style: note())
        ] else
          TextButton(
              onPressed: () => editSiteCost(context, site, contract: true),
              child: const Text('Set contract to track profit')),
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
        Text(
            paid == null
                ? 'Wage payments unavailable'
                : 'Wages paid  ${money(paid!)} · Included in payroll',
            style: note(13)),
      ]))
    ]);
  }
}

class _ExpenseRow extends StatelessWidget {
  final Project site;
  final MaterialExpense expense;
  const _ExpenseRow(this.site, this.expense);
  @override
  Widget build(BuildContext context) => FlowRow(
      leading: const Glyph(Icons.inventory_2_outlined, tone: 2),
      title: expense.item,
      subtitle: [
        DateFormat('d MMM y').format(expense.date),
        if (expense.note.isNotEmpty) expense.note
      ].join(' · '),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(money(expense.amount), style: face(15))),
        const Icon(Icons.chevron_right_rounded, size: 18, color: muted)
      ]),
      onTap: () => editSiteCost(context, site, expense: expense));
}

class _PurchaseHistory extends ConsumerStatefulWidget {
  final Project site;
  const _PurchaseHistory(this.site);
  @override
  ConsumerState<_PurchaseHistory> createState() => _PurchaseHistoryState();
}

class _PurchaseHistoryState extends ConsumerState<_PurchaseHistory> {
  String query = '';
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(widget.site.name), actions: [
        IconButton(
            tooltip: 'Add expense',
            icon: const Icon(Icons.add),
            onPressed: () => editSiteCost(context, widget.site))
      ]),
      body: ref.watch(materialExpensesProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => Center(
              child: TextButton(
                  onPressed: () => ref.invalidate(materialExpensesProvider),
                  child: const Text('Retry loading expenses'))),
          data: (all) {
            final results = all
                .where((e) =>
                    e.projectId == widget.site.id &&
                    '${e.item} ${e.note}'.toLowerCase().contains(query))
                .toList();
            final total =
                results.fold<int>(0, (sum, item) => sum + item.amountPaise);
            return ListView.builder(
                padding: gutter,
                itemCount: results.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Column(children: [
                      PageIntro('Materials',
                          '${results.length} entries · ${money(total / 100)}'),
                      TextField(
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Search materials or notes'),
                          onChanged: (s) =>
                              setState(() => query = s.trim().toLowerCase())),
                      gap,
                      if (results.isEmpty) const Text('No matching purchases.')
                    ]);
                  }
                  return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FlowGroup(
                          [_ExpenseRow(widget.site, results[i - 1])]));
                });
          }));
}

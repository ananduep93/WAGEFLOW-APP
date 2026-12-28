import '../../core/theme/flow_ui.dart';
import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/firebase_provider.dart';
import '../../models/worker.dart';
import '../../models/attendance.dart';
import '../../models/payment.dart';
import '../../models/advance_request.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';

class WorkerDashboard extends ConsumerStatefulWidget {
  const WorkerDashboard({super.key});
  @override
  ConsumerState<WorkerDashboard> createState() => _WorkerDashboardState();
}

class _WorkerDashboardState extends ConsumerState<WorkerDashboard> {
  String? selectedWorkerId;
  int tab = 0;
  Widget _choose(List<Worker> workers) => DropdownButtonFormField<String>(
      decoration: const InputDecoration(labelText: 'Choose employer record'),
      initialValue: workers.any((w) => w.id == selectedWorkerId)
          ? selectedWorkerId
          : null,
      items: workers
          .map((w) => DropdownMenuItem(
              value: w.id,
              child: Text(
                  '${w.name} · ${money(w.wageRate)}/day · ${w.businessId?.substring(0, (w.businessId!.length).clamp(0, 6)) ?? w.id}')))
          .toList(),
      isExpanded: true,
      onChanged: (id) => setState(() => selectedWorkerId = id));
  @override
  Widget build(BuildContext context) {
    final workerAsync = ref.watch(myWorkerRecordsProvider);
    return workerAsync.when(
        data: (workers) {
          if (workers.isEmpty) {
            return const SingleChildScrollView(
                padding: gutter,
                child: EmptyPanel(Icons.link_off, 'Account not linked',
                    'Ask your employer to add you using your email address to see attendance and wages.'));
          }
          if (workers.length > 1 &&
              !workers.any((w) => w.id == selectedWorkerId)) {
            return Padding(
                padding: const EdgeInsets.all(20), child: _choose(workers));
          }
          final worker = workers.length == 1
              ? workers.first
              : workers.firstWhere((w) => w.id == selectedWorkerId);
          final attendanceAsync =
              ref.watch(attendanceStreamProvider(worker.id));
          final paymentsAsync =
              ref.watch(paymentsForWorkerStreamProvider(worker.id));

          final requests =
              ref.watch(advanceRequestsForWorkerProvider(worker.id));
          final days = [...?attendanceAsync.value]
            ..sort((a, b) => b.date.compareTo(a.date));
          final paid = [...?paymentsAsync.value]
            ..sort((a, b) => b.date.compareTo(a.date));
          final advances = [...?requests.value]
            ..sort((a, b) => b.date.compareTo(a.date));
          final stream = [attendanceAsync, paymentsAsync, requests][tab];
          final count = [days.length, paid.length, advances.length][tab];
          final date = DateFormat('d MMM y');
          return ListView.builder(
              padding: gutter,
              itemCount: count + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (workers.length > 1) ...[_choose(workers), gap],
                        if (attendanceAsync.hasError || paymentsAsync.hasError)
                          const Text('Could not load wage totals.')
                        else if (!attendanceAsync.hasValue ||
                            !paymentsAsync.hasValue)
                          const LinearProgressIndicator()
                        else
                          _buildWorkerSummary(context, ref, worker, days, paid),
                        if (days.any((a) => a.needsReview))
                          const Text(
                              'Provisional figures. Ask your employer to check duplicate attendance.'),
                        Section('History',
                            action: TextButton.icon(
                                onPressed: () => _showRequestAdvanceDialog(
                                    context, ref, worker),
                                icon: const Icon(Icons.add_circle_outline,
                                    size: 18),
                                label: const Text('Request advance'))),
                        Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                color: line,
                                borderRadius: BorderRadius.circular(15)),
                            child: Row(children: [
                              for (final (index, label) in [
                                'Attendance',
                                'Payments',
                                'Advances'
                              ].indexed)
                                Expanded(
                                    child: InkWell(
                                        onTap: () =>
                                            setState(() => tab = index),
                                        child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 4, vertical: 12),
                                            decoration: BoxDecoration(
                                                color: tab == index
                                                    ? Colors.white
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(12)),
                                            child: Center(
                                                child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Text(label,
                                                        style:
                                                            face(14, color: tab == index ? teal : muted)))))))
                            ])),
                        gap,
                        if (stream.hasError)
                          const Text('Unable to load history.')
                        else if (stream.isLoading)
                          const LinearProgressIndicator()
                        else if (count == 0)
                          const EmptyPanel(Icons.history, 'No records yet',
                              'New entries will appear here.')
                      ]);
                }
                final j = i - 1;
                Widget row;
                if (tab == 0) {
                  final a = days[j];
                  final (label, color) = switch (a.status) {
                    AttendanceStatus.present => ('Present', teal),
                    AttendanceStatus.halfDay => ('Half day', amber),
                    AttendanceStatus.absent => ('Absent', rose)
                  };
                  row = FlowRow(
                      leading: const Glyph(Icons.calendar_today_outlined),
                      title: date.format(a.date),
                      subtitle: 'Wage · ${money(a.calculatedWage)}',
                      trailing: Flag(label, color: color));
                } else if (tab == 1) {
                  final p = paid[j];
                  row = FlowRow(
                      leading: const Glyph(
                          Icons.account_balance_wallet_outlined,
                          tone: 1),
                      title: money(p.amount),
                      subtitle: [
                        date.format(p.date.toLocal()),
                        if (p.note?.isNotEmpty == true) p.note!
                      ].join(' · '),
                      trailing: Flag(p.method.name.toUpperCase()));
                } else {
                  final r = advances[j];
                  row = FlowRow(
                      leading: const Glyph(Icons.payments_outlined, tone: 2),
                      title: money(r.amount),
                      subtitle: [
                        date.format(r.date.toLocal()),
                        if (r.note?.isNotEmpty == true) r.note!
                      ].join(' · '),
                      trailing: Flag(r.status.name.toUpperCase(),
                          color: switch (r.status) {
                            AdvanceStatus.pending => amber,
                            AdvanceStatus.approved => teal,
                            AdvanceStatus.rejected => rose
                          }));
                }
                return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FlowGroup([row]));
              });
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')));
  }

  Widget _buildWorkerSummary(BuildContext context, WidgetRef ref, Worker worker,
      List<Attendance> attendance, List<Payment> payments) {
    final month = WageTotals.forWorker(worker, attendance, payments,
        month: DateTime.now());
    final balance = WageTotals.forWorker(worker, attendance, payments).balance;
    final currentProjectName = worker.projectId == null
        ? null
        : ref.watch(workerSiteNameProvider(worker.projectId!)).when(
            data: (value) => value ?? 'Unavailable',
            error: (_, __) => 'Unavailable',
            loading: () => 'Loading…');

    return Column(children: [
      SummaryCard(
          title: 'Earned this month',
          value: money(month.earned),
          leftLabel: 'Paid this month',
          leftValue: money(month.paid),
          rightLabel: balance < 0 ? 'Advance balance' : 'Total pending',
          rightValue: money(balance.abs())),
      gap,
      FlowGroup([
        FlowRow(
            leading: const Glyph(Icons.apartment_rounded, tone: 1),
            title: currentProjectName == null
                ? 'No site assigned'
                : 'Assigned Site: $currentProjectName',
            subtitle: '${money(worker.wageRate)} per day')
      ])
    ]);
  }

  Future<void> _showRequestAdvanceDialog(
      BuildContext context, WidgetRef ref, Worker worker) async {
    final service = ref.read(firebaseServiceProvider);
    var amount = '', note = '';
    var saving = false;
    String? error;
    final id = const Uuid().v4();
    await showDialog<void>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (context, refresh) => AlertDialog(
                    title: const Text('Request Advance'),
                    scrollable: true,
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          enabled: !saving,
                          onChanged: (v) => amount = v,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                              labelText: 'Amount (₹)', errorText: error)),
                      const SizedBox(height: 16),
                      TextField(
                          enabled: !saving,
                          onChanged: (v) => note = v,
                          decoration: const InputDecoration(
                              labelText: 'Note (Optional)')),
                    ]),
                    actions: [
                      TextButton(
                          onPressed:
                              saving ? null : () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      ElevatedButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  if (saving) return;
                                  final value = positiveAmount(amount);
                                  if (value == null) {
                                    refresh(() =>
                                        error = 'Enter a positive amount in ₹');
                                    return;
                                  }
                                  refresh(() {
                                    saving = true;
                                    error = null;
                                  });
                                  try {
                                    await service.createAdvanceRequest(
                                        AdvanceRequest(
                                            id: id,
                                            workerId: worker.id,
                                            workerName: worker.name,
                                            amount: value,
                                            date: DateTime.now(),
                                            note: note.trim(),
                                            businessId: worker.businessId,
                                            projectId: worker.projectId));
                                    if (dialog.mounted) Navigator.pop(dialog);
                                  } catch (_) {
                                    if (dialog.mounted) {
                                      refresh(() {
                                        saving = false;
                                        error =
                                            'Could not send request. Try again.';
                                      });
                                    }
                                  }
                                },
                          child: Text(saving ? 'Sending…' : 'Send Request'))
                    ])));
  }
}

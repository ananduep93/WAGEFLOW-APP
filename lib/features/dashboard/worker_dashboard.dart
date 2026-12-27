import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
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
        if (workers.isEmpty) return _buildNotLinkedState();
        if (workers.length > 1 &&
            !workers.any((w) => w.id == selectedWorkerId)) {
          return Padding(
              padding: const EdgeInsets.all(20), child: _choose(workers));
        }
        final worker = workers.length == 1
            ? workers.first
            : workers.firstWhere((w) => w.id == selectedWorkerId);
        final attendanceAsync = ref.watch(attendanceStreamProvider(worker.id));
        final paymentsAsync =
            ref.watch(paymentsForWorkerStreamProvider(worker.id));

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (workers.length > 1) ...[
                _choose(workers),
                const SizedBox(height: 16)
              ],
              if (attendanceAsync.hasError || paymentsAsync.hasError)
                const Text('Could not load wage totals.')
              else if (!attendanceAsync.hasValue || !paymentsAsync.hasValue)
                const LinearProgressIndicator()
              else
                _buildWorkerSummary(context, ref, worker,
                    attendanceAsync.requireValue, paymentsAsync.requireValue),
              if (attendanceAsync.value?.any((a) => a.needsReview) == true)
                const Text(
                    'Provisional figures. Ask your employer to check duplicate attendance.'),
              const SizedBox(height: 32),
              const Text('Attendance history',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _buildAttendanceList(attendanceAsync),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                      child: Text('Advance Requests',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold))),
                  TextButton.icon(
                    onPressed: () =>
                        _showRequestAdvanceDialog(context, ref, worker),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Request New'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildAdvanceRequestsList(ref, worker.id),
              const SizedBox(height: 32),
              const Text('Payment history',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              _buildPaymentsList(paymentsAsync),
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text('Error: $e')),
    );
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

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, Color(0xFF303F9F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          if (worker.projectId != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.architecture, size: 14, color: Colors.white),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(
                          'Assigned Site: ${currentProjectName ?? "..."}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold))),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          const Text(
            'Total Earned This Month',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            money(month.earned),
            style: const TextStyle(
                color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                  child: _buildSummaryItem('Paid this month', money(month.paid),
                      Icons.check_circle_outline)),
              Expanded(
                  child: _buildSummaryItem('Balance (all time)', money(balance),
                      Icons.timer_outlined)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold)),
        Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ],
    );
  }

  Widget _buildAttendanceList(AsyncValue<List<Attendance>> attendanceAsync) {
    return attendanceAsync.when(
      data: (list) {
        final sortedList = [...list]..sort((a, b) => b.date.compareTo(a.date));
        if (sortedList.isEmpty) {
          return const Text('No attendance recorded yet.',
              style: TextStyle(color: Colors.grey));
        }
        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sortedList.length,
          itemBuilder: (context, index) {
            final a = sortedList[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                title: Text('${a.date.day}/${a.date.month}/${a.date.year}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: Text(a.status.name.toUpperCase(),
                    style: TextStyle(
                        color: a.status == AttendanceStatus.present
                            ? Colors.green
                            : Colors.orange,
                        fontWeight: FontWeight.bold)),
              ),
            );
          },
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, s) => Text('Error: $e'),
    );
  }

  Widget _buildPaymentsList(AsyncValue<List<Payment>> paymentsAsync) {
    return paymentsAsync.when(
      data: (list) {
        final sortedList = [...list]..sort((a, b) => b.date.compareTo(a.date));
        if (sortedList.isEmpty) {
          return const Text('No payments recorded yet.',
              style: TextStyle(color: Colors.grey));
        }
        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sortedList.length,
          itemBuilder: (context, index) {
            final p = sortedList[index];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
              title: Text(money(p.amount),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${p.date.day}/${p.date.month} • ${p.method.name.toUpperCase()}'),
                  if (p.note != null && p.note!.isNotEmpty)
                    Text('Note: ${p.note}',
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue.shade700,
                            fontStyle: FontStyle.italic)),
                ],
              ),
            );
          },
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, s) => Text('Error: $e'),
    );
  }

  Widget _buildNotLinkedState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.link_off, size: 80, color: Colors.grey.shade300),
            const SizedBox(height: 24),
            const Text(
              'Account Not Linked',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ask your business owner to add you using your email address so you can see your attendance and wages.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdvanceRequestsList(WidgetRef ref, String workerId) {
    final requestsAsync = ref.watch(advanceRequestsForWorkerProvider(workerId));

    return requestsAsync.when(
      data: (list) {
        if (list.isEmpty) {
          return const Text('No requests yet.',
              style: TextStyle(color: Colors.grey));
        }
        final sorted = [...list]..sort((a, b) => b.date.compareTo(a.date));

        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sorted.length,
          itemBuilder: (context, index) {
            final r = sorted[index];
            Color statusColor = Colors.orange;
            if (r.status == AdvanceStatus.approved) statusColor = Colors.green;
            if (r.status == AdvanceStatus.rejected) statusColor = Colors.red;

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(money(r.amount),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(DateFormat('dd MMM').format(r.date)),
                trailing: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    r.status.name.toUpperCase(),
                    style: TextStyle(
                        color: statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (e, s) => Text('Error: $e'),
    );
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

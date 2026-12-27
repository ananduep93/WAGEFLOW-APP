import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/payroll.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers/firebase_provider.dart';
import '../workers/worker_list_screen.dart';
import '../workers/worker_detail_screen.dart';
import '../../providers/dashboard_provider.dart';
import '../reports/reports_screen.dart';
import '../../models/worker.dart';

class OwnerDashboard extends ConsumerWidget {
  const OwnerDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workersAsync = ref.watch(workersStreamProvider);
    final stats = ref.watch(ownerStatsCalculationProvider);

    return workersAsync.when(
      data: (workers) {
        final days = ref.watch(allAttendanceStreamProvider);
        final payments = ref.watch(paymentsStreamProvider);
        if (days.hasError || payments.hasError) {
          return const Center(
              child: Text('Could not load attendance and payment totals.'));
        }
        if (!days.hasValue || !payments.hasValue) {
          return const Center(child: CircularProgressIndicator());
        }
        final conflicts = days.requireValue.where((a) => a.needsReview).length;
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(workersStreamProvider),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (conflicts > 0)
                  Text(
                      '$conflicts days have conflicting attendance. Totals are provisional until you confirm these dates in worker details.'),
                _buildSummaryGrid(context, ref, workers, stats),
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                        child: Text('Workers',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.bold))),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const WorkerListScreen()));
                      },
                      child: const Text('View All'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (workers.isEmpty)
                  _buildEmptyState()
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: workers.length > 5 ? 5 : workers.length,
                    itemBuilder: (context, index) {
                      final worker = workers[index];
                      final total = WageTotals.forWorker(
                          worker, days.requireValue, payments.requireValue);
                      return _buildWorkerCard(context, worker, total.balance);
                    },
                  ),
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text('Error: $e')),
    );
  }

  Widget _buildSummaryGrid(BuildContext context, WidgetRef ref,
      List<Worker> workers, OwnerStats stats) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      mainAxisExtent: 124,
      children: [
        _buildStatCard(
            'Wages today', money(stats.todayExpense), Icons.today, Colors.blue),
        _buildStatCard('Total Paid', money(stats.totalPaid), Icons.check_circle,
            AppColors.paid),
        _buildStatCard('Total Pending', money(stats.totalPending),
            Icons.pending_actions, AppColors.pending),
        _buildStatCard('Workers', workers.length.toString(), Icons.people,
            AppColors.primary),
        _buildActionCard(context, 'Mark Holiday', Icons.beach_access,
            Colors.orange, () => _markHolidayForAll(context, ref, workers)),
        _buildActionCard(
            context,
            'Business Report',
            Icons.picture_as_pdf,
            Colors.red,
            () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ReportsScreen()))),
      ],
    );
  }

  Widget _buildActionCard(BuildContext context, String title, IconData icon,
      Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(title,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: color, size: 24),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold))),
              Text(title,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkerCard(BuildContext context, Worker worker, double pending) {
    return Hero(
      tag: 'worker_${worker.id}',
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
            child: Text(
                worker.name.trim().isEmpty
                    ? '?'
                    : worker.name.trim().characters.first.toUpperCase(),
                style: const TextStyle(
                    color: AppColors.primary, fontWeight: FontWeight.bold)),
          ),
          title: Text(worker.name,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('Pending: ${money(pending)}',
              style: TextStyle(
                  color: pending > 0 ? AppColors.pending : Colors.grey)),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: () {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => WorkerDetailScreen(worker: worker)));
          },
        ),
      ),
    );
  }

  Future<void> _markHolidayForAll(
      BuildContext context, WidgetRef ref, List<Worker> workers) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark unrecorded days as holiday?'),
        content: const Text(
            'Only workers without attendance today will be marked absent and unpaid. Existing work will be kept.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm',
                  style: TextStyle(color: Colors.orange))),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        final count = await ref
            .read(firebaseServiceProvider)
            .markHoliday(workers, DateTime.now());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Holiday saved for $count workers.')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Could not mark holiday. $e')));
        }
      }
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Icon(Icons.person_add_outlined,
                size: 64, color: Colors.grey.shade200),
            const SizedBox(height: 16),
            const Text('No workers yet. Add your team to start.',
                style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

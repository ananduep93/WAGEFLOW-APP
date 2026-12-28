import 'team_attendance.dart';
import '../../core/theme/flow_ui.dart';
import '../../models/attendance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/payroll.dart';
import '../../core/providers/firebase_provider.dart';
import '../workers/worker_list_screen.dart';
import '../workers/worker_detail_screen.dart';
import '../../providers/dashboard_provider.dart';
import '../reports/reports_screen.dart';
import '../../models/worker.dart';

class OwnerDashboard extends ConsumerWidget {
  final VoidCallback? onWorkers;
  const OwnerDashboard({super.key, this.onWorkers});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = ref.watch(workersStreamProvider);
    final days = ref.watch(allAttendanceStreamProvider);
    final paid = ref.watch(paymentsStreamProvider);
    final stats = ref.watch(ownerStatsCalculationProvider);
    void refresh() {
      ref.invalidate(workersStreamProvider);
      ref.invalidate(allAttendanceStreamProvider);
      ref.invalidate(paymentsStreamProvider);
    }

    if ([team, days, paid].any((v) => v.hasError)) {
      return Center(
          child: TextButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry loading wages')));
    }
    if ([team, days, paid].any((v) => !v.hasValue)) {
      return const Center(child: CircularProgressIndicator());
    }
    final workers = team.requireValue;
    final records = days.requireValue;
    final today = dayOf(DateTime.now());
    final marks = {
      for (final a in records)
        if (dayOf(a.date) == today) a.workerId: a.status
    };
    int count(AttendanceStatus status) =>
        workers.where((w) => marks[w.id] == status).length;
    final present = count(AttendanceStatus.present),
        half = count(AttendanceStatus.halfDay),
        absent = count(AttendanceStatus.absent);
    final done = present + half + absent;
    final conflicts = records.where((a) => a.needsReview).length;
    void open(Worker w, [WorkerAction? action]) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => WorkerDetailScreen(worker: w, action: action)));
    void add() => showAddWorker(context, ref);
    Future<void> choosePayment() async {
      const action = WorkerAction.payment;
      if (workers.isEmpty) {
        add();
        return;
      }
      if (workers.length == 1) {
        open(workers.first, action);
        return;
      }
      var query = '';
      final w = await showModalBottomSheet<Worker>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
                final visible = workers
                    .where((w) => '${w.name} ${w.phone ?? ""}'
                        .toLowerCase()
                        .contains(query))
                    .toList();
                return Padding(
                    padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(ctx).bottom),
                    child: SizedBox(
                        height: MediaQuery.sizeOf(ctx).height * .65,
                        child: Column(children: [
                          Text('Record payment', style: face(21)),
                          const SizedBox(height: 6),
                          Text('Choose a worker', style: note()),
                          if (workers.length > 5)
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 0),
                                child: TextField(
                                    onChanged: (value) => update(() =>
                                        query = value.trim().toLowerCase()),
                                    decoration: const InputDecoration(
                                        prefixIcon: Icon(Icons.search_rounded),
                                        hintText: 'Search by name or phone'))),
                          gap,
                          if (visible.isEmpty)
                            const Text('No workers match this search.'),
                          Expanded(
                              child: ListView.builder(
                                  itemCount: visible.length,
                                  itemBuilder: (_, i) {
                                    final w = visible[i];
                                    final balance = WageTotals.forWorker(
                                            w, records, paid.requireValue)
                                        .balance;
                                    return FlowRow(
                                        leading: FaceTile(w.name),
                                        title: w.name,
                                        subtitle:
                                            '${money(w.wageRate)} per day',
                                        trailing: Flag(balance == 0
                                            ? 'Settled'
                                            : '${money(balance.abs())} ${balance > 0 ? "due" : "in advance"}'),
                                        onTap: () => Navigator.pop(ctx, w));
                                  }))
                        ])));
              }));
      if (context.mounted && w != null) open(w, action);
    }

    return RefreshIndicator(
        onRefresh: () async {
          refresh();
          await ref.read(workersStreamProvider.future);
        },
        child: ListView(
            padding: gutter,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SummaryCard(
                  title: stats.totalPending < 0
                      ? 'Advance balance'
                      : 'Wages pending',
                  value: money(stats.totalPending.abs()),
                  leftLabel: 'Earned today',
                  leftValue: money(stats.todayExpense),
                  rightLabel: 'Paid to date',
                  rightValue: money(stats.totalPaid)),
              if (conflicts > 0)
                Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                        'Provisional totals. Review $conflicts conflicting days in worker details.',
                        style: note(14, amber))),
              const SizedBox(height: 22),
              if (workers.isEmpty)
                Panel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Text('Add your first worker', style: face(19)),
                      const SizedBox(height: 6),
                      Text(
                          'Enter their name, email and daily wage. Then you can mark attendance and record payments.',
                          style: note(15)),
                      gap,
                      ElevatedButton.icon(
                          onPressed: add,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Add worker'))
                    ]))
              else ...[
                LayoutBuilder(builder: (_, constraints) {
                  final columns = constraints.maxWidth < 320 ||
                          MediaQuery.textScalerOf(context).scale(14) > 18
                      ? 2
                      : 4;
                  final buttons = [
                    _shortcut(
                        'Attendance',
                        Icons.fact_check_outlined,
                        0,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const TeamAttendance()))),
                    _shortcut('Payment', Icons.account_balance_wallet_outlined,
                        1, choosePayment),
                    _shortcut(
                        'Add worker', Icons.person_add_alt_1_rounded, 2, add),
                    _shortcut(
                        'Reports',
                        Icons.bar_chart_rounded,
                        3,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ReportsScreen())))
                  ];
                  return Wrap(runSpacing: 16, children: [
                    for (final button in buttons)
                      SizedBox(
                          width: constraints.maxWidth / columns, child: button)
                  ]);
                }),
                const SizedBox(height: 22),
                Panel(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Text("Today’s attendance",
                                style: face(17, weight: FontWeight.w700)),
                            if (workers.length > done)
                              TextButton(
                                  onPressed: () =>
                                      _markHolidayForAll(context, ref, workers),
                                  child: const Text('Mark holiday')),
                          ]),
                      Text('$done of ${workers.length} marked', style: note()),
                      gap,
                      ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Row(children: [
                            for (final part in [
                              (present, teal),
                              (half, const Color(0xffefaf52)),
                              (absent, const Color(0xffdf7667)),
                              (workers.length - done, line)
                            ])
                              if (part.$1 > 0)
                                Expanded(
                                    flex: part.$1,
                                    child:
                                        Container(color: part.$2, height: 7)),
                            if (workers.isEmpty)
                              Expanded(child: Container(color: line, height: 7))
                          ])),
                      gap,
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _key('Present', present, teal),
                            _key('Half day', half, const Color(0xffe69d30)),
                            _key('Absent', absent, const Color(0xffd66c60))
                          ])
                    ])),
                Section('Your team',
                    action: TextButton(
                        onPressed: onWorkers ??
                            () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const WorkerListScreen())),
                        child: const Text('View all'))),
                FlowGroup([
                  for (final w in workers.take(5))
                    _teamRow(
                        w,
                        WageTotals.forWorker(w, records, paid.requireValue)
                            .balance,
                        () => open(w))
                ])
              ]
            ]));
  }

  Widget _key(String label, int n, Color color) => Flexible(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
        CircleAvatar(backgroundColor: color, radius: 4),
        const SizedBox(width: 5),
        Flexible(
            child: Text.rich(TextSpan(
                text: '$label ',
                style: note(12),
                children: [TextSpan(text: '$n', style: face(13))])))
      ]));
  Widget _shortcut(String text, IconData icon, int tone, VoidCallback onTap) =>
      Semantics(
          button: true,
          child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(18),
              child: Column(children: [
                Glyph(icon, size: 54, tone: tone),
                const SizedBox(height: 8),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(text, style: face(14, weight: FontWeight.w600)))
              ])));
  Widget _teamRow(Worker w, double balance, VoidCallback open) => FlowRow(
      leading: FaceTile(w.name),
      title: w.name,
      subtitle: '${money(w.wageRate)} / day',
      onTap: open,
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(money(balance.abs()), style: face(16)),
        const SizedBox(height: 3),
        Text(
            balance == 0
                ? 'Settled'
                : balance > 0
                    ? 'Pending'
                    : 'In advance',
            style: note(12, balance == 0 ? teal : amber))
      ]));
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
}

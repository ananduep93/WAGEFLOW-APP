import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/payroll.dart';
import '../../core/providers/firebase_provider.dart';
import '../../core/theme/flow_ui.dart';
import '../../models/attendance.dart';
import '../../models/worker.dart';
import '../workers/worker_detail_screen.dart';

class TeamAttendance extends ConsumerStatefulWidget {
  const TeamAttendance({super.key});
  @override
  ConsumerState<TeamAttendance> createState() => _TeamAttendanceState();
}

class _TeamAttendanceState extends ConsumerState<TeamAttendance> {
  final day = dayOf(DateTime.now());
  final picks = <String, AttendanceStatus>{};
  String query = '';
  bool busy = false;
  static const options = [
    (AttendanceStatus.present, 'Full day', teal),
    (AttendanceStatus.halfDay, 'Half day', amber),
    (AttendanceStatus.absent, 'Absent', rose)
  ];
  Future<void> save(List<Worker> selected, double amount) async {
    if (busy || selected.isEmpty) return;
    final choices = {for (final w in selected) w.id: picks[w.id]!};
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title:
                    Text('Save ${DateFormat("d MMM").format(day)} attendance?'),
                scrollable: true,
                content: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final choice in options)
                        Text(
                            '${choice.$2} · ${choices.values.where((v) => v == choice.$1).length}',
                            style: note(15, ink)),
                      gap,
                      Text('Wages · ${money(amount)}',
                          style: face(19, color: teal)),
                      gap,
                      Text(
                          'Only selected workers will be marked. Existing entries stay unchanged. No WhatsApp messages will be sent.',
                          style: note(14))
                    ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Go back')),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Save attendance'))
                ]));
    if (!mounted || ok != true) return;
    setState(() => busy = true);
    try {
      final n = await ref
          .read(firebaseServiceProvider)
          .markUnrecorded(selected, day, choices);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Saved $n of ${selected.length} entries.${n == selected.length ? "" : " Check previously marked days."}')));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not save. Check your connection and retry.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final workers = ref.watch(workersStreamProvider);
    final days = ref.watch(allAttendanceStreamProvider);
    final sites = ref.watch(allProjectsStreamProvider).value;
    if (!days.hasValue || !workers.hasValue) {
      return Scaffold(
          appBar: AppBar(title: const Text('Attendance')),
          body: Center(
              child: days.hasError || workers.hasError
                  ? const Text('Could not load attendance.')
                  : const CircularProgressIndicator()));
    }
    final saved = {
      for (final a in days.requireValue)
        if (dayOf(a.date) == day) a.workerId: a
    };
    final team = workers.requireValue;
    final available = team.where((w) => !saved.containsKey(w.id)).toList();
    final selected = available.where((w) => picks.containsKey(w.id)).toList();
    final visible = [
      ...available,
      ...team.where((w) => saved.containsKey(w.id))
    ]
        .where(
            (w) => '${w.name} ${w.phone ?? ""}'.toLowerCase().contains(query))
        .toList();
    final total = selected.fold<double>(
        0,
        (sum, w) =>
            sum +
            switch (picks[w.id]) {
              AttendanceStatus.present => w.wageRate,
              AttendanceStatus.halfDay => w.wageRate / 2,
              _ => 0.0
            });
    return Scaffold(
        appBar: AppBar(title: const Text('Team attendance')),
        body: AbsorbPointer(
            absorbing: busy,
            child: ListView.builder(
                padding: gutter,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: visible.length + 1,
                itemBuilder: (ctx, i) {
                  if (i == 0) {
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(DateFormat('EEEE, d MMMM').format(day),
                              style: face(21)),
                          const SizedBox(height: 5),
                          Text(
                              available.isEmpty
                                  ? 'Everyone is marked. Tap a worker to edit.'
                                  : '${available.length} unmarked. Tap Details to change the site or notify a worker.',
                              style: note(14)),
                          gap,
                          if (team.length > 5) ...[
                            TextField(
                                onChanged: (s) => setState(
                                    () => query = s.trim().toLowerCase()),
                                decoration: const InputDecoration(
                                    hintText: 'Search by name or phone',
                                    prefixIcon: Icon(Icons.search))),
                            gap
                          ],
                          if (query.isEmpty && available.length > 1) ...[
                            OutlinedButton.icon(
                                icon: const Icon(Icons.done_all),
                                label: Text(selected.length == available.length
                                    ? 'Clear selections'
                                    : 'Set remaining to full day'),
                                onPressed: () => setState(() {
                                      if (selected.length == available.length) {
                                        picks.clear();
                                      } else {
                                        for (final w in available) {
                                          picks.putIfAbsent(w.id,
                                              () => AttendanceStatus.present);
                                        }
                                      }
                                    })),
                            gap
                          ],
                          if (visible.isEmpty)
                            const Text('No matching workers.')
                        ]);
                  }
                  final w = visible[i - 1];
                  final entry = saved[w.id];
                  final site = sites
                      ?.where((s) => s.id == w.projectId)
                      .firstOrNull
                      ?.name;
                  void edit() => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WorkerDetailScreen(
                              worker: w,
                              action: day == dayOf(DateTime.now())
                                  ? WorkerAction.attendance
                                  : null)));
                  return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Panel(
                          padding: EdgeInsets.zero,
                          child: Column(children: [
                            FlowRow(
                                leading: FaceTile(w.name),
                                title: w.name,
                                subtitle: entry != null
                                    ? '${options.firstWhere((o) => o.$1 == entry.status).$2} · ${money(entry.calculatedWage)}'
                                    : '${site ?? "No site"} · ${money(w.wageRate)}/day',
                                trailing: Text(
                                    entry != null ? 'Edit' : 'Details',
                                    style: face(14, color: teal)),
                                onTap: edit),
                            if (entry == null)
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 0, 12, 14),
                                  child: Row(children: [
                                    for (final option in options)
                                      Expanded(
                                          child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 3),
                                              child: Semantics(
                                                  selected:
                                                      picks[w.id] == option.$1,
                                                  button: true,
                                                  label: w.name,
                                                  child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      onTap: () => setState(() {
                                                            if (picks[w.id] ==
                                                                option.$1) {
                                                              picks
                                                                  .remove(w.id);
                                                            } else {
                                                              picks[w.id] =
                                                                  option.$1;
                                                            }
                                                          }),
                                                      child: Container(
                                                          constraints: const BoxConstraints(
                                                              minHeight: 50),
                                                          alignment:
                                                              Alignment.center,
                                                          decoration: BoxDecoration(
                                                              color: picks[w.id] == option.$1
                                                                  ? option.$3
                                                                  : option.$3
                                                                      .withValues(
                                                                          alpha:
                                                                              .08),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                      12)),
                                                          child: Text(option.$2,
                                                              textAlign: TextAlign.center,
                                                              style: face(14, color: picks[w.id] == option.$1 ? Colors.white : option.$3)))))))
                                  ]))
                          ])));
                })),
        bottomNavigationBar: available.isEmpty
            ? null
            : Material(
                color: Colors.white,
                child: SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Text('${selected.length} selected',
                                        style: note(15)),
                                    Text('Wages  ${money(total)}',
                                        style: face(17))
                                  ]),
                              gap,
                              ElevatedButton(
                                  onPressed: selected.isEmpty || busy
                                      ? null
                                      : () => save(selected, total),
                                  child: Text(
                                      busy ? 'Saving…' : 'Review attendance'))
                            ])))));
  }
}

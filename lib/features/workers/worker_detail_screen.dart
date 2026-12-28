import '../../core/theme/flow_ui.dart';
import '../../core/payroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../models/worker.dart';
import '../../models/attendance.dart';
import '../../models/payment.dart';
import '../../core/providers/firebase_provider.dart';
import '../../core/services/pdf_service.dart';
import '../../core/services/whatsapp_service.dart';

enum WorkerAction { attendance, payment }

class WorkerDetailScreen extends ConsumerStatefulWidget {
  final Worker worker;
  final WorkerAction? action;
  const WorkerDetailScreen({super.key, required this.worker, this.action});

  @override
  ConsumerState<WorkerDetailScreen> createState() => _WorkerDetailScreenState();
}

class _WorkerDetailScreenState extends ConsumerState<WorkerDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Worker _worker;
  bool _opened = false;
  bool _marking = false;
  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  final CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _worker = widget.worker;
    _tabController = TabController(
        length: 2,
        initialIndex: widget.action == WorkerAction.payment ? 1 : 0,
        vsync: this);

    _selectedDay = _focusedDay;
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(workersStreamProvider).value;
    if (live != null) {
      _worker = live.firstWhere((w) => w.id == widget.worker.id,
          orElse: () => _worker);
    }
    final attendanceAsync = ref.watch(attendanceStreamProvider(_worker.id));
    final paymentsAsync =
        ref.watch(paymentsForWorkerStreamProvider(_worker.id));
    final projectsAsync = ref.watch(allProjectsStreamProvider);

    String? currentProjectName;
    if (_worker.projectId != null) {
      projectsAsync.whenData((projects) {
        final matches = projects.where((p) => p.id == _worker.projectId);
        currentProjectName = matches.isNotEmpty ? matches.first.name : null;
      });
    }

    if (!_opened &&
        widget.action != null &&
        !attendanceAsync.isLoading &&
        !projectsAsync.isLoading &&
        !paymentsAsync.isLoading) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (widget.action == WorkerAction.payment) {
          _showAddPaymentDialog(context);
        } else if (attendanceAsync.hasValue) {
          _showMarkAttendanceDialog(context);
        }
      });
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          FaceTile(_worker.name, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text(_worker.name, overflow: TextOverflow.ellipsis))
        ]),
        actions: [
          IconButton(
            onPressed: () =>
                _shareWorkerDetails(attendanceAsync.value, paymentsAsync.value),
            tooltip: 'Share worker statement',
            icon: const Icon(Icons.share_outlined),
          ),
          IconButton(
            onPressed: () => _showEditWorkerDialog(context),
            tooltip: 'Edit worker',
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildWorkerStats(
              attendanceAsync.value, paymentsAsync.value, currentProjectName),
          TabBar(
            controller: _tabController,
            labelColor: AppColors.primary,
            unselectedLabelColor: muted,
            tabs: const [
              Tab(text: 'Attendance'),
              Tab(text: 'Payments'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildAttendanceTab(attendanceAsync),
                _buildPaymentsTab(paymentsAsync),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Material(
          color: Colors.white,
          child: SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: LayoutBuilder(builder: (_, constraints) {
                    final marked = attendanceAsync.value
                            ?.any((a) => isSameDay(a.date, _selectedDay)) ==
                        true;
                    final actions = [
                      ElevatedButton(
                          onPressed: attendanceAsync.hasValue &&
                                  !projectsAsync.isLoading
                              ? () {
                                  HapticFeedback.mediumImpact();
                                  if (!_marking) {
                                    _showMarkAttendanceDialog(context);
                                  }
                                }
                              : null,
                          child: Text(
                              '${marked ? "Edit" : "Mark"} ${DateFormat("d MMM").format(_selectedDay!)}',
                              textAlign: TextAlign.center)),
                      OutlinedButton(
                          onPressed: projectsAsync.isLoading
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  _showAddPaymentDialog(context);
                                },
                          child: const Text('Record payment',
                              textAlign: TextAlign.center))
                    ];
                    if (constraints.maxWidth < 310 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18) {
                      return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            actions.first,
                            const SizedBox(height: 8),
                            actions.last
                          ]);
                    }
                    return Row(children: [
                      Expanded(child: actions.first),
                      const SizedBox(width: 10),
                      Expanded(child: actions.last)
                    ]);
                  })))),
    );
  }

  Widget _buildWorkerStats(
      List<Attendance>? attendance, List<Payment>? payments, String? site) {
    final totals =
        WageTotals.forWorker(_worker, attendance ?? [], payments ?? []);
    return Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: Column(children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
              decoration: BoxDecoration(
                  color: AppColors.deep,
                  borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                for (final m in [
                  ('Earned', totals.earned),
                  ('Paid', totals.paid),
                  (
                    totals.balance < 0 ? 'Advance' : 'Pending',
                    totals.balance.abs()
                  )
                ])
                  Expanded(
                      child: Column(children: [
                    Text(m.$1, style: note(13, Colors.white70)),
                    const SizedBox(height: 6),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                            attendance == null || payments == null
                                ? '—'
                                : money(m.$2),
                            style: face(20, color: mint)))
                  ]))
              ])),
          Row(children: [
            Expanded(
                child: Text(site ?? '${money(_worker.wageRate)} / day',
                    style: face(14), overflow: TextOverflow.ellipsis)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                return IconButton(
                  tooltip: 'Rate ${index + 1} stars',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    try {
                      await ref
                          .read(firebaseServiceProvider)
                          .updateWorkerRating(_worker.id, index + 1.0);
                    } catch (_) {
                      _message('Could not update rating.');
                    }
                  },
                  icon: Icon(
                    index < _worker.rating ? Icons.star : Icons.star_border,
                    color: const Color(0xffdf972f),
                    size: 22,
                  ),
                );
              }),
            ),
          ])
        ]));
  }

  Widget _buildAttendanceTab(AsyncValue<List<Attendance>> attendanceAsync) {
    return attendanceAsync.when(
        data: (attendanceList) {
          final attendanceMap = {
            for (var a in attendanceList)
              DateTime(a.date.year, a.date.month, a.date.day): a
          };

          final review = attendanceList.where((a) => a.needsReview).toList();
          return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(children: [
                    if (review.isNotEmpty)
                      Text(
                          'Conflicting records. Select and confirm attendance for ${review.map((a) => DateFormat("d MMM y").format(a.date)).join(", ")}.'),
                    TableCalendar<Attendance>(
                      firstDay: DateTime.utc(2020, 1, 1),
                      lastDay: DateTime.utc(2030, 12, 31),
                      focusedDay: _focusedDay,
                      calendarFormat: _calendarFormat,
                      availableCalendarFormats: const {
                        CalendarFormat.month: "Month"
                      },
                      selectedDayPredicate: (day) =>
                          isSameDay(_selectedDay, day),
                      onDaySelected: (selectedDay, focusedDay) {
                        setState(() {
                          _selectedDay = selectedDay;
                          _focusedDay = focusedDay;
                        });
                      },
                      rowHeight: 44,
                      daysOfWeekHeight: 26,
                      onPageChanged: (d) => _focusedDay = d,
                      headerStyle: HeaderStyle(
                          titleCentered: true,
                          titleTextStyle: face(17),
                          formatButtonVisible: false),
                      calendarStyle: CalendarStyle(
                          selectedDecoration: const BoxDecoration(
                              shape: BoxShape.circle, color: teal),
                          todayDecoration: const BoxDecoration(
                              color: soft, shape: BoxShape.circle),
                          todayTextStyle: face(15, color: teal)),
                      calendarBuilders:
                          CalendarBuilders(markerBuilder: (_, day, __) {
                        final a = attendanceMap[dayOf(day)];
                        if (a == null) return null;
                        final color = switch (a.status) {
                          AttendanceStatus.present => teal,
                          AttendanceStatus.absent => rose,
                          AttendanceStatus.halfDay => amber
                        };
                        return Positioned(
                            bottom: 0,
                            child: CircleAvatar(
                                radius: 4,
                                backgroundColor: Colors.white,
                                child: CircleAvatar(
                                    radius: 3, backgroundColor: color)));
                      }),
                    ),
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Wrap(spacing: 14, runSpacing: 8, children: [
                          _LegendItem(color: teal, label: 'Present'),
                          _LegendItem(color: amber, label: 'Half day'),
                          _LegendItem(color: rose, label: 'Absent')
                        ]))
                  ])));
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')));
  }

  Widget _buildPaymentsTab(AsyncValue<List<Payment>> paymentsAsync) {
    return paymentsAsync.when(
        data: (payments) {
          // Sort payments by date (newest first)
          final sortedPayments = [...payments]
            ..sort((a, b) => b.date.compareTo(a.date));

          if (sortedPayments.isEmpty) {
            return const SingleChildScrollView(
                padding: gutter,
                child: EmptyPanel(Icons.payments_outlined, 'No payments yet',
                    'Use the button below to record a payment.'));
          }
          return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              itemCount: sortedPayments.length,
              itemBuilder: (context, index) {
                final payment = sortedPayments[index];
                return Dismissible(
                    key: Key(payment.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      color: Colors.red,
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    confirmDismiss: (direction) async {
                      final approved = payment.id.startsWith('advance_');
                      final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                                  title: const Text('Delete payment?'),
                                  content: Text(approved
                                      ? 'Deleting this advance payment returns its request to pending.'
                                      : 'Remove this payment from the wage balance?'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel')),
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Delete'))
                                  ]));
                      if (confirmed == true && mounted) {
                        try {
                          await ref
                              .read(firebaseServiceProvider)
                              .deletePayment(payment.id);
                          _message('Payment deleted');
                        } catch (e) {
                          _message('Could not delete payment. $e');
                        }
                      }
                      // Firestore removes the row when the transaction commits.
                      return false;
                    },
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FlowGroup([
                          FlowRow(
                              leading: const Glyph(Icons.payments_outlined),
                              title: money(payment.amount),
                              subtitle: [
                                DateFormat('d MMM y').format(payment.date),
                                if (payment.note?.isNotEmpty == true)
                                  payment.note!
                              ].join(' · '),
                              trailing: Flag(payment.method.name.toUpperCase()))
                        ])));
              });
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')));
  }

  void _showMarkAttendanceDialog(BuildContext context) {
    final projectsAsync = ref.read(allProjectsStreamProvider);
    String? selectedProjectId = _worker.projectId;
    final matching = ref
        .read(attendanceStreamProvider(_worker.id))
        .value
        ?.where((a) => isSameDay(a.date, _selectedDay));
    if (matching != null && matching.isNotEmpty) {
      selectedProjectId = matching.first.projectId ?? _worker.projectId;
    }
    bool notifyWhatsApp = true;

    showStatefulDialog(
      context: context,
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text(
            '${_worker.name} · ${DateFormat("d MMM y").format(_selectedDay!)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            projectsAsync.when(
              data: (projects) => DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: projects.any((p) => p.id == selectedProjectId)
                    ? selectedProjectId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Select Site',
                ),
                items: projects
                    .map((p) =>
                        DropdownMenuItem(value: p.id, child: Text(p.name)))
                    .toList(),
                onChanged: (val) => setState(() => selectedProjectId = val),
              ),
              loading: () => const CircularProgressIndicator(),
              error: (_, __) => const Text('Error loading sites'),
            ),
            const SizedBox(height: 16),
            CheckboxListTile(
              title: const Text('Notify via WhatsApp',
                  style: TextStyle(fontSize: 14)),
              value: notifyWhatsApp,
              onChanged: (val) => setState(() => notifyWhatsApp = val ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.check_circle, color: teal),
              title: const Text('Full Day (Present)'),
              onTap: () => _markAttendance(
                  AttendanceStatus.present, selectedProjectId, notifyWhatsApp),
            ),
            ListTile(
              leading: const Icon(Icons.timelapse, color: amber),
              title: const Text('Half Day'),
              onTap: () => _markAttendance(
                  AttendanceStatus.halfDay, selectedProjectId, notifyWhatsApp),
            ),
            ListTile(
              leading: const Icon(Icons.cancel, color: rose),
              title: const Text('Absent'),
              onTap: () => _markAttendance(
                  AttendanceStatus.absent, selectedProjectId, notifyWhatsApp),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _markAttendance(
      AttendanceStatus status, String? projectId, bool notifyWhatsApp) async {
    if (_marking) return;
    _marking = true;
    Navigator.pop(context);
    final day = dayOf(_selectedDay!);
    double wage = _worker.wageRate;
    if (status == AttendanceStatus.halfDay) wage /= 2;
    if (status == AttendanceStatus.absent) wage = 0;

    final attendance = Attendance(
      id: attendanceId(_worker.id, day),
      workerId: _worker.id,
      date: day,
      status: status,
      calculatedWage: wage,
      projectId: projectId,
    );

    try {
      await ref.read(firebaseServiceProvider).markAttendance(attendance);
    } catch (e) {
      _message('Could not save attendance. $e');
      return;
    } finally {
      _marking = false;
    }
    if (!mounted) return;
    _message('Attendance saved');

    if (notifyWhatsApp && _worker.phone != null && _worker.phone!.isNotEmpty) {
      final dateStr = DateFormat('dd MMM yyyy').format(attendance.date);
      final msg = WhatsAppService.formatAttendanceMessage(
          _worker.name, dateStr, status.name, wage);
      await WhatsAppService.sendMessage(phone: _worker.phone!, message: msg);
    }
  }

  void _showAddPaymentDialog(BuildContext context) {
    final amountController = TextEditingController();
    final id = const Uuid().v4();
    var method = PaymentMethod.cash;
    String? paymentError;
    final noteController = TextEditingController();
    final projectsAsync = ref.read(allProjectsStreamProvider);
    String? selectedProjectId = _worker.projectId;
    bool notifyWhatsApp = true;
    bool isSaving = false;

    showStatefulDialog(
      context: context,
      builder: (context, setState) => AlertDialog(
        title: Text('Payment to ${_worker.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              projectsAsync.when(
                data: (projects) => DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: projects.any((p) => p.id == selectedProjectId)
                      ? selectedProjectId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Select Site',
                  ),
                  items: projects
                      .map((p) =>
                          DropdownMenuItem(value: p.id, child: Text(p.name)))
                      .toList(),
                  onChanged: (val) => setState(() => selectedProjectId = val),
                ),
                loading: () => const CircularProgressIndicator(),
                error: (_, __) => const Text('Error loading sites'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<PaymentMethod>(
                  initialValue: method,
                  decoration:
                      const InputDecoration(labelText: 'Payment method'),
                  items: PaymentMethod.values
                      .map((m) => DropdownMenuItem(
                          value: m, child: Text(m.name.toUpperCase())))
                      .toList(),
                  onChanged:
                      isSaving ? null : (v) => setState(() => method = v!)),
              const SizedBox(height: 16),
              if (paymentError != null)
                Text(paymentError!, style: const TextStyle(color: rose)),
              TextField(
                controller: amountController,
                decoration: const InputDecoration(
                    labelText: 'Amount (₹)', prefixText: '₹'),
                keyboardType: TextInputType.number,
                enabled: !isSaving,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                    labelText: 'Message to worker (Optional)',
                    hintText: 'e.g. Weekly wage, Bonus'),
                maxLines: 2,
                enabled: !isSaving,
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                title: const Text('Notify via WhatsApp',
                    style: TextStyle(fontSize: 14)),
                value: notifyWhatsApp,
                onChanged: (val) =>
                    setState(() => notifyWhatsApp = val ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                enabled: !isSaving,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: isSaving
                ? null
                : () async {
                    if (!isSaving) {
                      final amount = positiveAmount(amountController.text);
                      if (amount == null) {
                        setState(
                            () => paymentError = 'Enter a positive amount.');
                        return;
                      }

                      setState(() => isSaving = true);

                      try {
                        final payment = Payment(
                          id: id,
                          workerId: _worker.id,
                          amount: amount,
                          date: DateTime.now(),
                          method: method,
                          note: noteController.text.trim(),
                          businessId: _worker.businessId,
                          projectId: selectedProjectId ?? _worker.projectId,
                        );
                        await ref
                            .read(firebaseServiceProvider)
                            .addPayment(payment);

                        if (notifyWhatsApp &&
                            _worker.phone != null &&
                            _worker.phone!.isNotEmpty) {
                          final dateStr =
                              DateFormat('dd MMM yyyy').format(payment.date);
                          final msg = WhatsAppService.formatPaymentMessage(
                              _worker.name,
                              amount,
                              dateStr,
                              payment.method.name,
                              payment.note);
                          await WhatsAppService.sendMessage(
                              phone: _worker.phone!, message: msg);
                        }

                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        if (context.mounted) {
                          setState(() => isSaving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error: $e')));
                        }
                      }
                    }
                  },
            child: isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Confirm Payment'),
          ),
        ],
      ),
    );
  }

  // Helper for stateful dialog
  void showStatefulDialog(
      {required BuildContext context,
      required Widget Function(BuildContext, StateSetter) builder}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(builder: builder),
    );
  }

  void _showEditWorkerDialog(BuildContext context) {
    String? workerError;
    final nameController = TextEditingController(text: _worker.name);
    final phoneController = TextEditingController(text: _worker.phone ?? '');
    final wageController =
        TextEditingController(text: _worker.wageRate.toString());
    bool isSaving = false;

    showStatefulDialog(
      context: context,
      builder: (context, setState) => AlertDialog(
        title: const Text('Edit Worker Details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (workerError != null)
                Text(workerError!, style: const TextStyle(color: rose)),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                ),
                enabled: !isSaving,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone (Optional)',
                ),
                keyboardType: TextInputType.phone,
                enabled: !isSaving,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: wageController,
                decoration: const InputDecoration(
                  labelText: 'Daily Wage (₹)',
                ),
                keyboardType: TextInputType.number,
                enabled: !isSaving,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: isSaving
                ? null
                : () async {
                    if (!isSaving) {
                      final wage = positiveAmount(wageController.text);
                      if (nameController.text.trim().isEmpty || wage == null) {
                        setState(() => workerError =
                            'Enter a name and a positive daily wage.');
                        return;
                      }
                      setState(() => isSaving = true);
                      final updatedWorker = Worker(
                        id: _worker.id,
                        name: nameController.text.trim(),
                        phone: phoneController.text.trim().isEmpty
                            ? null
                            : phoneController.text.trim(),
                        wageRate: wage,
                        rating: _worker.rating,
                        projectId: _worker.projectId,
                        businessId: _worker.businessId,
                        email: _worker.email,
                      );
                      try {
                        await ref
                            .read(firebaseServiceProvider)
                            .updateWorker(updatedWorker);
                      } catch (_) {
                        if (context.mounted) {
                          setState(() {
                            isSaving = false;
                            workerError = 'Could not update worker.';
                          });
                        }
                        return;
                      }
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Worker details updated!')));
                      }
                    }
                  },
            child: isSaving
                ? const CircularProgressIndicator()
                : const Text('Save Changes'),
          ),
        ],
      ),
    );
  }

  void _shareWorkerDetails(
      List<Attendance>? attendance, List<Payment>? payments) async {
    if (attendance == null || payments == null) return;

    // Show loading snackbar
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Generating PDF report...'),
          duration: Duration(seconds: 1)),
    );

    try {
      await PdfService.shareWorkerReport(_worker, attendance, payments);
    } catch (_) {
      _message('Could not create the worker statement.');
    }
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

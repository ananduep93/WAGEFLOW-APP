import 'dart:async';
import 'package:wageflow/models/material_expense.dart';
import 'package:flutter/material.dart';
import 'package:wageflow/core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wageflow/core/providers/firebase_provider.dart';
import 'package:wageflow/core/providers/profile_provider.dart';
import 'package:wageflow/core/services/firebase_service.dart';
import 'package:wageflow/features/dashboard/dashboard_screen.dart';
import 'package:wageflow/features/dashboard/project_list_screen.dart';
import 'package:wageflow/models/worker.dart';
import 'package:wageflow/models/attendance.dart';
import 'package:wageflow/models/payment.dart';
import 'package:wageflow/models/project.dart';
import 'package:wageflow/models/advance_request.dart';
import 'package:wageflow/models/app_user.dart';
import 'package:wageflow/core/payroll.dart';

class MemoryService extends Fake implements FirebaseService {
  Map<String, AttendanceStatus> batch = {};
  @override
  Future<int> markUnrecorded(List<Worker> workers, DateTime date,
      Map<String, AttendanceStatus> choices) async {
    batch = choices;
    return choices.length;
  }

  final changes = StreamController<List<MaterialExpense>>.broadcast();
  final materials = <String, MaterialExpense>{};
  @override
  Stream<List<MaterialExpense>> getMaterialExpenses() async* {
    yield materials.values.toList();
    yield* changes.stream;
  }

  @override
  Future<void> saveMaterialExpense(MaterialExpense expense) async {
    materials[expense.id] = expense;
    changes.add(materials.values.toList());
  }

  @override
  Future<void> deleteMaterialExpense(MaterialExpense expense) async {
    materials.remove(expense.id);
    changes.add(materials.values.toList());
  }

  Worker? updated;
  Worker? added;
  Project? site;

  @override
  Future<void> addWorker(Worker worker) async {
    added = worker;
  }

  @override
  Future<void> addProject(Project project) async {
    site = project;
  }

  int processed = 0;
  @override
  Future<void> updateWorker(Worker w) async {
    updated = w;
  }

  @override
  Future<void> createAdvanceRequest(AdvanceRequest r) async {
    fail('Unexpected submission');
  }

  final marks = <Attendance>[];
  final payments = <Payment>[];
  @override
  Future<void> markAttendance(Attendance a) async {
    marks.add(a);
  }

  @override
  Future<void> updateAdvanceStatus(String id, AdvanceStatus status) async {
    processed++;
  }

  @override
  Future<void> addPayment(Payment p) async {
    payments.add(p);
  }
}

void main() {
  for (final role in UserRole.values) {
    testWidgets('Audit ${role.name}', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = MemoryService();
      addTearDown(service.changes.close);
      final now = DateTime.now();
      final workers = [
        for (final name in ['Ravi', 'Nisha', 'Arun'])
          Worker(
              id: name,
              name: name,
              wageRate: 1000,
              rating: 4,
              email: '$name@example.invalid',
              projectId: 'p',
              businessId: 'b')
      ];
      final sites = [
        Project(
            id: 'p',
            name: 'Kochi Villa',
            location: 'Kochi',
            businessId: 'b',
            createdAt: now,
            contractAmount: 250000)
      ];
      final days = [
        for (final w in workers)
          for (int d = 0; d < 3; d++)
            Attendance(
                id: '${w.id}$d',
                workerId: w.id,
                date: now.subtract(Duration(
                    days: d == 2 ? 45 : (w.id != "Ravi" && d == 0 ? 2 : d))),
                status: AttendanceStatus.present,
                calculatedWage: 1000,
                projectId: 'p')
      ];
      final paid = [
        Payment(
            id: '1',
            workerId: 'Ravi',
            amount: 1200,
            date: now,
            method: PaymentMethod.cash,
            projectId: 'p')
      ];
      final requests = [
        AdvanceRequest(
            id: 'r',
            workerId: 'Ravi',
            workerName: 'Ravi',
            amount: 500,
            date: now,
            businessId: 'b')
      ];

      await tester.pumpWidget(ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) async => AppUser(
                uid: 'b',
                name: 'Demo',
                email: 'demo@example.invalid',
                role: role)),
            firebaseServiceProvider.overrideWithValue(service),
            workersStreamProvider.overrideWith((ref) => Stream.value(workers)),
            myWorkerRecordsProvider
                .overrideWith((ref) => Stream.value([workers.first])),
            workerSiteNameProvider('p')
                .overrideWith((ref) => Stream.value('Kochi Villa')),
            allProjectsStreamProvider
                .overrideWith((ref) => Stream.value(sites)),
            projectsStreamProvider.overrideWith((ref) => Stream.value(sites)),
            allAttendanceStreamProvider
                .overrideWith((ref) => Stream.value(days)),
            paymentsStreamProvider.overrideWith((ref) => Stream.value(paid)),
            allPaymentsStreamProvider.overrideWith((ref) => Stream.value(paid)),
            ownerAdvanceRequestsProvider
                .overrideWith((ref) => Stream.value(requests)),
            advanceRequestsForWorkerProvider('Ravi')
                .overrideWith((ref) => Stream.value(requests)),
            for (final w in workers)
              attendanceStreamProvider(w.id).overrideWith((ref) =>
                  Stream.value(days.where((a) => a.workerId == w.id).toList())),
            for (final w in workers)
              paymentsForWorkerStreamProvider(w.id).overrideWith((ref) =>
                  Stream.value(paid.where((p) => p.workerId == w.id).toList())),
          ],
          child: MaterialApp(
              theme: AppTheme.build(), home: const DashboardScreen())));
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(412, 900);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      if (role == UserRole.worker) {
        final earned = days
                .where((a) => a.workerId == 'Ravi' && sameMonth(a.date, now))
                .length *
            1000;
        expect(find.text(money(earned)), findsOneWidget);
        expect(find.text('Assigned Site: Kochi Villa'), findsOneWidget);
        await tap('Payments');
        expect(find.text('CASH'), findsOneWidget);
        await tap('Advances');
        expect(find.text('PENDING'), findsOneWidget);
        await tap('Request advance');
        await tester.enterText(find.byType(TextField).first, '-500');
        await tap('Send Request');
        expect(find.text('Enter a positive amount in ₹'), findsOneWidget);
      } else {
        await tap('Attendance');
        await tap('Full day');
        await tester.tap(find.text('Half day').first);
        await tester.pumpAndSettle();
        expect(find.text('Wages  ${money(1500)}'), findsOneWidget);
        await tap('Review attendance');
        await tap('Save attendance');
        expect(service.batch, {
          'Nisha': AttendanceStatus.halfDay,
          'Arun': AttendanceStatus.present
        });
        await tap('Payment');
        expect(find.text('Choose a worker'), findsOneWidget);
        await tap('Ravi');
        expect(find.text('Confirm Payment'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(service.marks, isEmpty);
        expect(service.payments, isEmpty);
        await tap('Add worker');
        await tester.enterText(find.byType(TextField).at(0), 'Manu');
        await tester.enterText(
            find.byType(TextField).at(1), 'manu@example.invalid');
        await tester.enterText(find.byType(TextField).at(3), '800');
        await tap('Save Worker');
        expect(service.added!.name, 'Manu');
        expect(service.added!.wageRate, 800);

        await tap('Reports');
        expect(find.text('Payment reconciliation'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tap('Requests');
        final approve = tester
            .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Approve'))
            .onPressed!;
        approve();
        approve();
        await tester.pumpAndSettle();
        expect(find.text('Confirm payment'), findsOneWidget);
        await tap('Confirm payment');
        expect(service.processed, 1);
        await tap('Sites');
        await tap('Add site');
        final siteFields = find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField));
        await tester.enterText(siteFields.at(0), 'Warehouse');
        await tester.enterText(siteFields.at(1), 'Thrissur');
        await tester.enterText(siteFields.at(2), '300000');
        await tap('Create Site');
        expect(service.site!.name, 'Warehouse');
        expect(service.site!.contractAmount, 300000);
        await tap('Kochi Villa');
        expect(find.text(money(241000)), findsOneWidget);
        await tap('Add expense');
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Cement');
        await tester.enterText(fields.at(1), '-10');
        await tap('Save expense');
        expect(service.materials, isEmpty);
        await tester.enterText(fields.at(1), '3500.50');
        await tester.enterText(fields.at(2), '10 bags');
        await tap('Save expense');
        expect(service.materials.values.single.projectId, 'p');
        expect(find.text(money(237499.5)), findsOneWidget);
        await tester.ensureVisible(find.text('Cement'));
        await tap('Cement');
        await tester.enterText(fields.at(1), '250000');
        await tap('Save changes');
        expect(service.materials.length, 1);
        expect(find.text('Estimated loss'), findsOneWidget);
        await tap('Cement');
        await tester.tap(find.byTooltip('Delete expense'));
        await tester.pumpAndSettle();
        await tap('Delete');
        expect(service.materials, isEmpty);
        expect(find.text(money(241000)), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tap('Workers');
        await tester.enterText(find.byType(TextField).first, 'raVi');
        await tester.pumpAndSettle();
        expect(find.text('Arun'), findsNothing);
        await tap('Ravi');
        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        await tap('Save Changes');
        expect(service.updated!.rating, 4);
        expect(service.updated!.projectId, 'p');
        for (final label in ['Full Day (Present)', 'Half Day']) {
          await tester.tap(find.textContaining(RegExp(r'^(Edit|Mark) \d')));
          await tester.pumpAndSettle();
          await tap(label);
        }
        expect(service.marks.map((a) => a.id).toSet(), hasLength(1));
        expect(service.marks.last.projectId, 'p');
        expect(service.marks.last.calculatedWage, 500);

        await tap('Payments');
        await tap('Record payment');
        await tester.enterText(find.byType(TextField).first, '750');
        await tap('Confirm Payment');
        expect(service.payments.single.amount, 750);
        expect(service.payments.single.workerId, 'Ravi');
        expect(service.payments.single.projectId, 'p');
      }
    });
  }
}

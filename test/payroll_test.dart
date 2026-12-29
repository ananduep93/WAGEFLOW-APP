import 'package:wageflow/core/site_costs.dart';
import 'package:wageflow/models/material_expense.dart';
import 'package:wageflow/models/project.dart';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:hive/hive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wageflow/core/payroll.dart';
import 'package:wageflow/core/services/firebase_service.dart';
import 'package:wageflow/core/services/pdf_service.dart';
import 'package:wageflow/core/services/auth_service.dart';
import 'package:wageflow/models/worker.dart';
import 'package:wageflow/models/attendance.dart';
import 'package:wageflow/models/payment.dart';
import 'package:wageflow/models/advance_request.dart';

class _User extends Fake implements User {
  bool deleted = false;
  @override
  String get uid => 'business';
  @override
  String get email => 'test@example.invalid';
  @override
  Future<void> delete() async {
    deleted = true;
  }
}

class _Auth extends Fake implements FirebaseAuth {
  @override
  final _User currentUser = _User();
}

void main() {
  final date = DateTime(2026, 1, 1);
  final worker = Worker(
      id: 'w',
      name: 'A',
      email: 'test@example.invalid',
      wageRate: 1000,
      businessId: 'business',
      rating: 4,
      projectId: 'site');
  final other = Worker(
      id: 'o',
      name: 'B',
      email: 'other@example.invalid',
      wageRate: 800,
      businessId: 'business');
  Attendance day(String id, double wage, {DateTime? when}) => Attendance(
      id: id,
      workerId: 'w',
      date: when ?? date,
      status: wage == 500 ? AttendanceStatus.halfDay : AttendanceStatus.present,
      calculatedWage: wage,
      businessId: 'business',
      projectId: 'site');
  AdvanceRequest request(double amount) => AdvanceRequest(
      id: 'r',
      workerId: 'w',
      workerName: 'A',
      amount: amount,
      date: date,
      businessId: 'business',
      projectId: 'site');
  late FakeFirebaseFirestore db;
  late FirebaseService service;
  late _Auth auth;
  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = _Auth();
    service = FirebaseService(store: db, auth: auth);
    await service.addWorker(worker);
  });
  Project site(String id, {double? contract = 10000}) => Project(
      id: id,
      name: id,
      location: 'Kochi',
      businessId: 'business',
      createdAt: date,
      contractAmount: contract);
  MaterialExpense purchase(
          {String id = 'x',
          String project = 'site',
          int amount = 125075,
          int revision = 0}) =>
      MaterialExpense(
          id: id,
          projectId: project,
          item: 'Cement',
          amountPaise: amount,
          date: date,
          note: '10 bags',
          revision: revision);
  test('Site cost uses only assigned labour and materials, preserving paise',
      () {
    final ledger = SiteCosts.byProject([day('w', 1000)],
        [purchase(), purchase(id: 'y', project: 'second', amount: 800000)]);
    expect(ledger['site']!.profit(site('site')), 7749.25);
    expect(ledger['second']!.total, 8000);
    expect(ledger['second']!.profit(site('second', contract: 7000)), -1000);
    expect(ledger['second']!.profit(site('second', contract: 8000)), 0);
    expect(ledger['second']!.profit(site('second', contract: null)), isNull);
  });
  test('Expenses persist by owner, prevent stale edits and support deletion',
      () async {
    await service.addProject(site('site'));
    await service.addProject(site('other'));
    await db
        .collection('material_expenses')
        .doc('foreign')
        .collection('items')
        .doc('y')
        .set(purchase().toMap());
    await service.saveMaterialExpense(purchase());
    final stored = (await service.getMaterialExpenses().first).single;
    expect([
      stored.projectId,
      stored.amount,
      stored.note,
      stored.date,
      stored.revision
    ], [
      'site',
      1250.75,
      '10 bags',
      date,
      1
    ]);
    await expectLater(service.deleteProject('site'), throwsStateError);
    await expectLater(
        service.saveMaterialExpense(purchase(project: 'other', revision: 1)),
        throwsStateError);
    await service.saveMaterialExpense(purchase(amount: 100, revision: 1));
    await expectLater(
        service.saveMaterialExpense(purchase(amount: 200, revision: 1)),
        throwsStateError);
    await expectLater(service.deleteMaterialExpense(stored), throwsStateError);
    final current = (await service.getMaterialExpenses().first).single;
    expect(current.amount, 1);
    await service.deleteMaterialExpense(current);
    expect(await service.getMaterialExpenses().first, isEmpty);
  });
  test('Reject invalid costs and wrong-owner site updates', () async {
    await service.addProject(site('site', contract: null));
    await service.updateContract('site', 1234.25);
    expect((await service.getProjects().first).single.contractAmount, 1234.25);
    await db
        .collection('projects')
        .doc('not-mine')
        .set({'businessId': 'foreign'});
    await expectLater(
        service.saveMaterialExpense(purchase(project: 'not-mine')),
        throwsStateError);
    await expectLater(
        service.updateContract('not-mine', 1000), throwsStateError);
    await expectLater(
        service.saveMaterialExpense(purchase(amount: -1)), throwsArgumentError);
    await expectLater(
        service.saveMaterialExpense(purchase(amount: 0)), throwsArgumentError);
    expect(await service.getMaterialExpenses().first, isEmpty);
  });

  test('full day then half day replaces the wage and keeps the site', () async {
    await service.markAttendance(day('a', 1000));
    await service.markAttendance(day('b', 500, when: DateTime.utc(2026, 1, 1)));
    final stored = (await db.collection('attendance').get()).docs.single;
    expect(stored['calculatedWage'], 500);
    expect(stored['projectId'], 'site');
    expect(
        (await service.getAllAttendanceForOwner().first).single.calculatedWage,
        500);
  });
  test(
      'legacy duplicate flagged until corrected, independent of document order',
      () {
    final legacy = [day('a', 1000), day('b', 500)];
    expect(dailyRecords(legacy).single.needsReview, isTrue);
    final fixed = day(attendanceId('w', date), 500);
    expect(dailyRecords([fixed, ...legacy]), [fixed]);
    expect(dailyRecords([...legacy, fixed]), [fixed]);
    expect(attendanceId('w', DateTime(2026, 1, 11)),
        isNot(attendanceId('w', DateTime(2026, 11, 1))));
  });
  test('Team attendance saves chosen wages and preserves previous entries',
      () async {
    await service.addWorker(other);
    final choices = {
      'w': AttendanceStatus.halfDay,
      'o': AttendanceStatus.present
    };
    expect(await service.markUnrecorded([worker, other], date, choices), 2);
    expect(
        await service.markUnrecorded(
            [worker, other], date, {'w': AttendanceStatus.absent}),
        0);
    final saved = (await service.getAttendanceForWorker('w').first).single;
    expect(saved.calculatedWage, 500);
    expect(saved.projectId, 'site');
    expect(
        (await service.getAttendanceForWorker('o').first).single.calculatedWage,
        800);
  });
  test('holiday only fills gaps and can be retried', () async {
    await service.addWorker(other);
    await service.markAttendance(day('a', 1000));
    expect(await service.markHoliday([worker, other], date), 1);
    expect(await service.markHoliday([worker, other], date), 0);
    expect(
        (await service.getAttendanceForWorker('w').first).single.calculatedWage,
        1000);
  });
  test('two approvals produce one payment, deletion returns it to pending',
      () async {
    await service.createAdvanceRequest(request(500));
    await service.updateAdvanceStatus('r', AdvanceStatus.approved);
    await service.updateAdvanceStatus('r', AdvanceStatus.approved);
    final stored = (await db.collection('payments').get()).docs.single;
    expect(stored['amount'], 500);
    expect(stored['projectId'], 'site');
    expect(stored['advanceRequestId'], 'r');
    await service.deletePayment(stored.id);
    expect((await db.collection('payments').get()).docs, isEmpty);
    expect((await service.getAdvanceRequestsForOwner().first).single.status,
        AdvanceStatus.pending);
  });
  test('rejected request cannot be paid', () async {
    await service.createAdvanceRequest(request(500));
    await service.updateAdvanceStatus('r', AdvanceStatus.rejected);
    await expectLater(service.updateAdvanceStatus('r', AdvanceStatus.approved),
        throwsStateError);
    expect((await db.collection('payments').get()).docs, isEmpty);
  });
  test('negative or invalid amounts never reach payroll', () async {
    for (final input in [
      '-500',
      '0',
      '0.00',
      'abc',
      'NaN',
      'Infinity',
      '1.001',
      '1e3'
    ]) {
      expect(positiveAmount(input), isNull);
    }
    expect(positiveAmount(' 250.50 '), 250.50);
    await expectLater(
        service.createAdvanceRequest(request(-500)), throwsArgumentError);
    expect((await db.collection('advance_requests').get()).docs, isEmpty);
  });
  test('editing contact details preserves assignment and rating', () async {
    await service.updateWorker(Worker(
        id: 'w',
        name: 'Updated',
        email: worker.email,
        wageRate: 1500,
        businessId: 'business'));
    final changed = (await service.getWorkers().first).single;
    expect(changed.rating, 4);
    expect(changed.projectId, 'site');
    expect(changed.wageRate, 1500);
  });
  test('worker sees multiple matches and site is resolved by assignment',
      () async {
    await db
        .collection('workers')
        .doc('second')
        .set({...worker.toMap(), 'id': 'second', 'businessId': 'other'});
    await db
        .collection('projects')
        .doc('site')
        .set({'name': 'Site A', 'businessId': 'other'});
    expect(await service.getMyWorkerRecords().first, hasLength(2));
    expect(await service.siteName('site').first, 'Site A');
  });
  test('worker monthly figures, full business report and 30-day cutoff', () {
    final days = [
      day('a', 1000),
      day('b', 1000, when: DateTime(2025, 12, 3)),
      day('c', 1000, when: DateTime(2025, 12, 2))
    ];
    final payments = [
      Payment(
          id: 'p',
          workerId: 'w',
          amount: 200,
          date: date,
          method: PaymentMethod.upi)
    ];
    final month = WageTotals.forWorker(worker, days, payments, month: date);
    expect(month.earned, 1000);
    expect(month.paid, 200);
    expect(WageTotals.forWorker(worker, days, payments).balance, 2800);
    final rows = PdfService.rows(
        BusinessReport.monthly, [worker, other], days, payments, date);
    expect(rows.map((r) => r.first), ['A', 'B']);
    expect(rows.first.last, '800.00');
    expect(PdfService.recentDays(days, date).map((a) => a.id), ['a', 'b']);
  });
  test('Hive round-trip keeps the site, business and payment type', () async {
    final temp = await Directory.systemTemp.createTemp('wageflow-test-');
    addTearDown(() async {
      await Hive.close();
      await temp.delete(recursive: true);
    });
    Hive.init(temp.path);
    Hive.registerAdapter(AttendanceAdapter());
    Hive.registerAdapter(AttendanceStatusAdapter());
    Hive.registerAdapter(PaymentMethodAdapter());
    Hive.registerAdapter(PaymentAdapter());
    var box = await Hive.openBox('sample');
    await box.put('work', day('a', 500));
    await box.put(
        'pay',
        Payment(
            id: 'p',
            workerId: 'w',
            date: date,
            amount: 25,
            method: PaymentMethod.upi,
            businessId: 'business',
            projectId: 'site'));
    await box.close();
    box = await Hive.openBox('sample');
    final a = box.get('work') as Attendance;
    final p = box.get('pay') as Payment;
    expect([a.businessId, a.projectId, a.status],
        ['business', 'site', AttendanceStatus.halfDay]);
    expect([p.businessId, p.projectId, p.method],
        ['business', 'site', PaymentMethod.upi]);
  });
  test('wrong owner cannot approve or delete another business payment',
      () async {
    await db
        .collection('advance_requests')
        .doc('r')
        .set({...request(500).toMap(), 'businessId': 'other'});
    await db.collection('payments').doc('manual').set({'businessId': 'other'});
    await expectLater(service.updateAdvanceStatus('r', AdvanceStatus.approved),
        throwsStateError);
    await expectLater(service.deletePayment('manual'), throwsStateError);
    expect((await db.collection('payments').get()).docs.single.id, 'manual');
    expect((await db.collection('advance_requests').doc('r').get())['status'],
        'pending');
  });
  for (final role in ['owner', 'worker']) {
    test('deleting a $role removes identity and only owned data', () async {
      await db.collection('users').doc('business').set({'role': role});
      await db
          .collection('workers')
          .doc('unrelated')
          .set({'businessId': 'other'});
      final expenses = db.collection('material_expenses');
      await expenses
          .doc('business')
          .collection('items')
          .doc('own')
          .set(purchase().toMap());
      await expenses
          .doc('other')
          .collection('items')
          .doc('other')
          .set(purchase().toMap());
      await AuthService(store: db, auth: auth).deleteAccount();
      expect(
          (await expenses.doc('business').collection('items').doc('own').get())
              .exists,
          role == 'worker');
      expect(
          (await expenses.doc('other').collection('items').doc('other').get())
              .exists,
          isTrue);
      expect(auth.currentUser.deleted, isTrue);
      expect(
          (await db.collection('users').doc('business').get()).exists, isFalse);
      expect((await db.collection('workers').doc('w').get()).exists,
          role == 'worker');
      expect((await db.collection('workers').doc('unrelated').get()).exists,
          isTrue);
    });
  }
}

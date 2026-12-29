import '../../models/material_expense.dart';
import '../payroll.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../models/worker.dart';
import '../../models/attendance.dart';
import '../../models/payment.dart';
import '../../models/advance_request.dart';
import '../../models/project.dart';

class FirebaseService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  FirebaseService({FirebaseFirestore? store, FirebaseAuth? auth})
      : _firestore = store ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  String? get _uid => _auth.currentUser?.uid;
  String? get _email => _auth.currentUser?.email;

  // OWNER: Get all workers added by this owner
  Stream<List<Worker>> getWorkers() {
    if (_uid == null) return Stream.value([]);
    return _firestore
        .collection('workers')
        .where('businessId', isEqualTo: _uid)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Worker.fromMap(doc.data())).toList());
  }

  Stream<List<Worker>> getMyWorkerRecords() {
    final email = _email?.trim().toLowerCase();
    if (email == null || email.isEmpty) return Stream.value([]);
    return _firestore
        .collection('workers')
        .where('email', isEqualTo: email)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Worker.fromMap(doc.data())).toList());
  }

  Stream<String?> siteName(String id) => _firestore
      .collection('projects')
      .doc(id)
      .snapshots()
      .map((doc) => doc.data()?['name'] as String?);

  String get _owner => _uid ?? (throw StateError('Sign in again.'));
  void _validateWorker(Worker w) {
    if (w.name.trim().isEmpty || w.wageRate <= 0 || !w.wageRate.isFinite) {
      throw ArgumentError('Enter a name and positive daily wage.');
    }
  }

  Future<void> addWorker(Worker worker) async {
    _validateWorker(worker);
    final workerData = worker.toMap();
    workerData['email'] = worker.email.trim().toLowerCase();
    workerData['businessId'] = _owner; // Link to Owner
    await _firestore.collection('workers').doc(worker.id).set(workerData);
  }

  Future<void> updateWorker(Worker worker) async {
    _validateWorker(worker);
    if (worker.businessId != _owner) {
      throw StateError('Worker belongs to another account.');
    }
    await _firestore.collection('workers').doc(worker.id).update({
      'name': worker.name.trim(),
      'phone': worker.phone,
      'wageRate': worker.wageRate,
    });
  }

  // ATTENDANCE
  Stream<List<Attendance>> getAttendanceForWorker(String workerId) {
    return _firestore
        .collection('attendance')
        .where('workerId', isEqualTo: workerId)
        .snapshots()
        .map((snapshot) => dailyRecords(snapshot.docs
            .map((doc) => Attendance.fromMap({...doc.data(), 'id': doc.id}))));
  }

  // OWNER Dashboard: Get all attendance (to calculate totals) - Filtered by Business
  Stream<List<Attendance>> getAllAttendanceForOwner() {
    if (_uid == null) return Stream.value([]);
    return _firestore
        .collection('attendance')
        .where('businessId', isEqualTo: _uid)
        .snapshots()
        .map((snapshot) => dailyRecords(snapshot.docs
            .map((doc) => Attendance.fromMap({...doc.data(), 'id': doc.id}))));
  }

  Future<void> markAttendance(Attendance attendance) async {
    final id = attendanceId(attendance.workerId, attendance.date);
    final data = {...attendance.toMap(), 'id': id, 'businessId': _owner};
    await _firestore.collection('attendance').doc(id).set(data);
  }

  Future<int> markHoliday(List<Worker> workers, DateTime day) => markUnrecorded(
      workers, day, {for (final w in workers) w.id: AttendanceStatus.absent});

  // Preserve old UUID records as well as concurrent writes from another device.
  Future<int> markUnrecorded(List<Worker> workers, DateTime day,
      Map<String, AttendanceStatus> choices) async {
    final owner = _owner;
    final collection = _firestore.collection('attendance');
    final rows = await collection
        .where('businessId', isEqualTo: owner)
        .get(const GetOptions(source: Source.server));
    final recorded = rows.docs
        .map((d) => Attendance.fromMap(d.data()))
        .where((a) => dayOf(a.date) == dayOf(day))
        .map((a) => a.workerId)
        .toSet();
    final unmarked = workers
        .where((w) =>
            w.businessId == owner &&
            choices.containsKey(w.id) &&
            !recorded.contains(w.id))
        .toList();
    if (unmarked.length > 450) {
      throw StateError('Too many workers for one update. Mark individually.');
    }
    return _firestore.runTransaction((tx) async {
      final missing = <Attendance>[];
      for (final worker in unmarked) {
        final id = attendanceId(worker.id, day);
        if (!(await tx.get(collection.doc(id))).exists) {
          final status = choices[worker.id]!;
          missing.add(Attendance(
              id: id,
              workerId: worker.id,
              date: dayOf(day),
              status: status,
              calculatedWage: switch (status) {
                AttendanceStatus.present => worker.wageRate,
                AttendanceStatus.halfDay => worker.wageRate / 2,
                AttendanceStatus.absent => 0,
              },
              businessId: owner,
              projectId: worker.projectId));
        }
      }
      for (final a in missing) {
        tx.set(collection.doc(a.id), a.toMap());
      }
      return missing.length;
    });
  }

  // PAYMENTS
  Stream<List<Payment>> getPaymentsForWorker(String workerId) {
    return _firestore
        .collection('payments')
        .where('workerId', isEqualTo: workerId)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Payment.fromMap(doc.data())).toList());
  }

  // OWNER Dashboard: Get all payments (to calculate totals) - Filtered by Business
  Stream<List<Payment>> getAllPaymentsForOwner() {
    if (_uid == null) return Stream.value([]);
    return _firestore
        .collection('payments')
        .where('businessId', isEqualTo: _uid)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Payment.fromMap(doc.data())).toList());
  }

  Future<void> addPayment(Payment payment) async {
    if (!payment.amount.isFinite || payment.amount <= 0) {
      throw ArgumentError('Invalid payment');
    }
    final data = payment.toMap();
    data['businessId'] = _owner;
    await _firestore.collection('payments').doc(payment.id).set(data);
  }

  Future<void> deletePayment(String paymentId) async {
    final owner = _owner;
    final payment = _firestore.collection('payments').doc(paymentId);
    await _firestore.runTransaction((tx) async {
      final record = (await tx.get(payment)).data();
      if (record == null || record['businessId'] != owner) {
        throw StateError('Payment unavailable.');
      }
      final requestId = record['advanceRequestId'] as String?;
      if (requestId != null) {
        final request =
            _firestore.collection('advance_requests').doc(requestId);
        final data = (await tx.get(request)).data();
        if (data?['businessId'] != owner || data?['paymentId'] != paymentId) {
          throw StateError('Advance reference mismatch.');
        }
        tx.update(
            request, {'status': 'pending', 'paymentId': FieldValue.delete()});
      } else if ((record['note'] as String? ?? '')
          .startsWith('Advance Approved:')) {
        throw StateError(
            'Check this older advance manually before removing it.');
      }
      tx.delete(payment);
    });
  }

  // BUSINESS PROFILE
  Future<void> updateBusinessProfile(Map<String, dynamic> data) async {
    if (_uid == null) return;
    await _firestore
        .collection('business')
        .doc(_uid)
        .set(data, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> getBusinessProfile() {
    if (_uid == null) return Stream.value(null);
    return _firestore
        .collection('business')
        .doc(_uid)
        .snapshots()
        .map((doc) => doc.data());
  }

  // ADVANCE REQUESTS
  Future<void> createAdvanceRequest(AdvanceRequest request) async {
    if (!request.amount.isFinite ||
        request.amount <= 0 ||
        request.businessId == null ||
        _uid == null) {
      throw ArgumentError('Invalid advance request');
    }
    final data = request.toMap();
    await _firestore.collection('advance_requests').doc(request.id).set(data);
  }

  Stream<List<AdvanceRequest>> getAdvanceRequestsForWorker(String workerId) {
    return _firestore
        .collection('advance_requests')
        .where('workerId', isEqualTo: workerId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => AdvanceRequest.fromMap(doc.data()))
            .toList());
  }

  Stream<List<AdvanceRequest>> getAdvanceRequestsForOwner() {
    if (_uid == null) return Stream.value([]);
    return _firestore
        .collection('advance_requests')
        .where('businessId', isEqualTo: _uid)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => AdvanceRequest.fromMap(doc.data()))
            .toList());
  }

  Future<void> updateAdvanceStatus(
      String requestId, AdvanceStatus status) async {
    final owner = _owner;
    final ref = _firestore.collection('advance_requests').doc(requestId);
    if (status == AdvanceStatus.pending) {
      throw ArgumentError('Choose approve or reject.');
    }
    await _firestore.runTransaction((tx) async {
      final data = (await tx.get(ref)).data();
      if (data == null || data['businessId'] != owner) {
        throw StateError('Request unavailable.');
      }
      if (data['status'] == status.name) return;
      if (data['status'] != 'pending') {
        throw StateError('This request was already processed.');
      }
      final update = <String, dynamic>{'status': status.name};
      if (status == AdvanceStatus.approved) {
        final r = AdvanceRequest.fromMap(data);
        if (!r.amount.isFinite || r.amount <= 0) {
          throw StateError('Invalid amount. Reject this request.');
        }
        final worker =
            (await tx.get(_firestore.collection('workers').doc(r.workerId)))
                .data();
        if (worker == null || worker['businessId'] != owner) {
          throw StateError('Worker unavailable.');
        }
        final payment =
            _firestore.collection('payments').doc('advance_$requestId');
        if ((await tx.get(payment)).exists) {
          throw StateError('Payment already recorded. Review the records.');
        }
        final p = Payment(
            id: payment.id,
            workerId: r.workerId,
            amount: r.amount,
            date: DateTime.now(),
            method: PaymentMethod.cash,
            note: 'Advance Approved: ${r.note ?? ""}',
            projectId: r.projectId ?? worker['projectId'] as String?,
            businessId: owner);
        tx.set(payment, {...p.toMap(), 'advanceRequestId': requestId});
        update['paymentId'] = payment.id;
      }
      tx.update(ref, update);
    });
  }

  // PROJECTS (SITES)
  Stream<List<Project>> getProjects() {
    if (_uid == null) return Stream.value([]);
    return _firestore
        .collection('projects')
        .where('businessId', isEqualTo: _uid)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Project.fromMap(doc.data())).toList());
  }

  Future<void> addProject(Project project) async {
    if (_uid == null) return;
    final data = project.toMap();
    data['businessId'] = _uid;
    await _firestore.collection('projects').doc(project.id).set(data);
  }

  CollectionReference<Map<String, dynamic>> _materials(String uid) =>
      _firestore.collection('material_expenses').doc(uid).collection('items');

  Stream<List<MaterialExpense>> getMaterialExpenses() {
    if (_uid == null) return Stream.value([]);
    return _materials(_owner).snapshots().map((snapshot) => snapshot.docs
        .map((d) => MaterialExpense.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) {
        final order = b.date.compareTo(a.date);
        return order != 0 ? order : a.item.compareTo(b.item);
      }));
  }

  Future<void> _checkSite(Transaction tx, String id, String owner) async {
    final project = await tx.get(_firestore.collection('projects').doc(id));
    if (project.data()?['businessId'] != owner) {
      throw StateError('Site unavailable.');
    }
  }

  Future<void> updateContract(String siteId, double amount) async {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError('Invalid contract');
    }
    final owner = _owner;
    await _firestore.runTransaction((tx) async {
      await _checkSite(tx, siteId, owner);
      tx.update(_firestore.collection('projects').doc(siteId),
          {'contractAmount': amount});
    });
  }

  Future<void> saveMaterialExpense(MaterialExpense entry) =>
      _changeExpense(entry, remove: false);
  Future<void> deleteMaterialExpense(MaterialExpense entry) =>
      _changeExpense(entry, remove: true);

  Future<void> _changeExpense(MaterialExpense entry,
      {required bool remove}) async {
    if (entry.item.trim().isEmpty ||
        entry.item.trim().length > 80 ||
        entry.note.trim().length > 200 ||
        entry.amountPaise < 1 ||
        entry.amountPaise > 99999999999999 ||
        dayOf(entry.date).isAfter(dayOf(DateTime.now()))) {
      throw ArgumentError('Invalid expense.');
    }
    final owner = _owner;
    final ref = _materials(owner).doc(entry.id);
    await _firestore.runTransaction((tx) async {
      await _checkSite(tx, entry.projectId, owner);
      final old = (await tx.get(ref)).data();
      if (old == null
          ? remove || entry.revision != 0
          : old['projectId'] != entry.projectId ||
              old['revision'] != entry.revision) {
        throw StateError('The expense changed. Reopen it and try again.');
      }
      if (remove) {
        tx.delete(ref);
      } else {
        tx.set(ref, {...entry.toMap(), 'revision': entry.revision + 1});
      }
    });
  }

  Future<void> deleteProject(String projectId) async {
    final owner = _owner;
    final expenses = await _materials(owner)
        .where('projectId', isEqualTo: projectId)
        .limit(1)
        .get(const GetOptions(source: Source.server));
    if (expenses.docs.isNotEmpty) {
      throw StateError('Remove material expenses before deleting the site.');
    }
    await _firestore.runTransaction((tx) async {
      await _checkSite(tx, projectId, owner);
      tx.delete(_firestore.collection('projects').doc(projectId));
    });
  }

  Future<void> updateWorkerRating(String workerId, double rating) async {
    await _firestore
        .collection('workers')
        .doc(workerId)
        .update({'rating': rating});
  }

  Future<void> assignWorkerToProject(String workerId, String? projectId) async {
    await _firestore
        .collection('workers')
        .doc(workerId)
        .update({'projectId': projectId});
  }
}

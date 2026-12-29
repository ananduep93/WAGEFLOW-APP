import '../../models/material_expense.dart';
import '../site_costs.dart';
import '../../features/auth/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/firebase_service.dart';
import '../../models/worker.dart';
import '../../models/attendance.dart';
import '../../models/payment.dart';
import '../../models/advance_request.dart';
import '../../models/project.dart';

final firebaseServiceProvider = Provider<FirebaseService>((ref) {
  ref.watch(authStateProvider.select((value) => value.value?.uid));
  return FirebaseService();
});

final workersStreamProvider = StreamProvider.autoDispose<List<Worker>>((ref) {
  return ref.watch(firebaseServiceProvider).getWorkers();
});

final allProjectsStreamProvider =
    StreamProvider.autoDispose<List<Project>>((ref) {
  return ref.watch(firebaseServiceProvider).getProjects();
});

// For workers to find their own record linked by email
final myWorkerRecordsProvider = StreamProvider.autoDispose<List<Worker>>((ref) {
  return ref.watch(firebaseServiceProvider).getMyWorkerRecords();
});

final workerSiteNameProvider = StreamProvider.autoDispose
    .family<String?, String>(
        (ref, id) => ref.watch(firebaseServiceProvider).siteName(id));

final paymentsStreamProvider = StreamProvider.autoDispose<List<Payment>>((ref) {
  return ref.watch(firebaseServiceProvider).getAllPaymentsForOwner();
});

final allPaymentsStreamProvider =
    StreamProvider.autoDispose<List<Payment>>((ref) {
  return ref.watch(firebaseServiceProvider).getAllPaymentsForOwner();
});

final attendanceStreamProvider = StreamProvider.autoDispose
    .family<List<Attendance>, String>((ref, workerId) {
  return ref.watch(firebaseServiceProvider).getAttendanceForWorker(workerId);
});

final allAttendanceStreamProvider =
    StreamProvider.autoDispose<List<Attendance>>((ref) {
  return ref.watch(firebaseServiceProvider).getAllAttendanceForOwner();
});

final paymentsForWorkerStreamProvider =
    StreamProvider.autoDispose.family<List<Payment>, String>((ref, workerId) {
  return ref.watch(firebaseServiceProvider).getPaymentsForWorker(workerId);
});

final advanceRequestsForWorkerProvider = StreamProvider.autoDispose
    .family<List<AdvanceRequest>, String>((ref, workerId) {
  return ref
      .watch(firebaseServiceProvider)
      .getAdvanceRequestsForWorker(workerId);
});

final ownerAdvanceRequestsProvider =
    StreamProvider.autoDispose<List<AdvanceRequest>>((ref) {
  return ref.watch(firebaseServiceProvider).getAdvanceRequestsForOwner();
});

final pendingAdvanceRequestsCountProvider = Provider.autoDispose<int>((ref) {
  final requestsAsync = ref.watch(ownerAdvanceRequestsProvider);
  return requestsAsync.maybeWhen(
    data: (requests) =>
        requests.where((r) => r.status == AdvanceStatus.pending).length,
    orElse: () => 0,
  );
});

final materialExpensesProvider =
    StreamProvider.autoDispose<List<MaterialExpense>>(
        (ref) => ref.watch(firebaseServiceProvider).getMaterialExpenses());

final siteCostsProvider =
    Provider.autoDispose<AsyncValue<Map<String, SiteCosts>>>((ref) {
  final attendance = ref.watch(allAttendanceStreamProvider);
  final expenses = ref.watch(materialExpensesProvider);
  return attendance.when(
      loading: () => const AsyncLoading(),
      error: (e, st) => AsyncError(e, st),
      data: (days) =>
          expenses.whenData((items) => SiteCosts.byProject(days, items)));
});

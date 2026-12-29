import '../models/attendance.dart';
import '../models/material_expense.dart';
import '../models/project.dart';

/// Costs incurred to date, independent of when earned wages are actually paid.
class SiteCosts {
  final int labourPaise, materialPaise;
  final bool needsReview;
  int get totalPaise => labourPaise + materialPaise;
  double get total => totalPaise / 100;
  double get labour => labourPaise / 100;
  double get materials => materialPaise / 100;
  const SiteCosts(
      {this.labourPaise = 0, this.materialPaise = 0, this.needsReview = false});

  double? profit(Project site) {
    final contract = site.contractAmount;
    if (contract == null || contract <= 0) return null;
    return ((contract * 100).round() - totalPaise) / 100;
  }

  static Map<String, SiteCosts> byProject(
      Iterable<Attendance> days, Iterable<MaterialExpense> expenses) {
    final wages = <String, double>{};
    final costs = <String, int>{};
    final review = <String>{};
    for (final a in days) {
      final id = a.projectId;
      if (id == null) continue;
      wages[id] = (wages[id] ?? 0) + a.calculatedWage;
      if (a.needsReview) review.add(id);
    }
    for (final e in expenses) {
      costs[e.projectId] = (costs[e.projectId] ?? 0) + e.amountPaise;
    }
    return {
      for (final id in {...wages.keys, ...costs.keys})
        id: SiteCosts(
            labourPaise: ((wages[id] ?? 0) * 100).round(),
            materialPaise: costs[id] ?? 0,
            needsReview: review.contains(id))
    };
  }
}

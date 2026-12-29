class MaterialExpense {
  final String id, projectId, item, note;
  final DateTime date;
  final int amountPaise, revision;
  const MaterialExpense(
      {required this.id,
      required this.projectId,
      required this.item,
      required this.date,
      required this.amountPaise,
      this.note = '',
      this.revision = 0});

  double get amount => amountPaise / 100;

  factory MaterialExpense.fromMap(String id, Map<String, dynamic> data) =>
      MaterialExpense(
          id: id,
          projectId: data['projectId'] as String,
          item: data['item'] as String,
          date: DateTime.parse(data['date'] as String),
          amountPaise: data['amountPaise'] as int,
          note: data['note'] as String,
          revision: data['revision'] as int);

  Map<String, dynamic> toMap() => {
        'projectId': projectId,
        'item': item.trim(),
        'note': note.trim(),
        'amountPaise': amountPaise,
        'date': date.toIso8601String().substring(0, 10),
        'revision': revision
      };
}

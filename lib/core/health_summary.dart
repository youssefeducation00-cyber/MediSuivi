import 'app_store.dart';
import 'care_plan.dart';

/// Descriptive local summary; no clinical thresholds or inferred adherence.
class HealthSummary {
  HealthSummary(this.store, {DateTime? now, this.days = 7})
    : now = now ?? DateTime.now();
  final AppStore store;
  final DateTime now;
  final int days;

  List<Map<String, dynamic>> get measures {
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: days - 1));
    return store.list('measures').where((row) {
      final date = DateTime.tryParse('${row['date']}')?.toLocal();
      return store.patientDiseases.contains(row['disease'] ?? 'Diabète') &&
          date != null &&
          !date.isBefore(start) &&
          !date.isAfter(now);
    }).toList()..sort(
      (a, b) =>
          DateTime.parse('${b['date']}')
              .compareTo(DateTime.parse('${a['date']}')),
    );
  }

  int get recordedDays => measures
      .map((m) {
        final d = DateTime.parse('${m['date']}').toLocal();
        return '${d.year}-${d.month}-${d.day}';
      })
      .toSet()
      .length;

  List<Map<String, dynamic>> get pendingReminders {
    final plan = CarePlan(store);
    final day = now.toIso8601String().substring(0, 10);
    return store
        .list('reminders')
        .where(
          (r) =>
              r['enabled'] != false &&
              plan.configured(r) &&
              r['completedDate'] != day &&
              !(r['recurrence'] == 'weekdays' && now.weekday > 5),
        )
        .toList()
      ..sort((a, b) => '${a['time']}'.compareTo('${b['time']}'));
  }

  /// Counts explicit events, never treats absent entries as missed doses.
  int events(String status) {
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: days - 1));
    var count = 0;
    for (final r in store.list('reminders')) {
      for (final event in r['history'] is List ? r['history'] as List : []) {
        if (event is! Map || event['status'] != status) continue;
        final at = DateTime.tryParse('${event['at']}')?.toLocal();
        if (at != null && !at.isBefore(start) && !at.isAfter(now)) count++;
      }
    }
    return count;
  }
}

import 'dart:math';

import 'app_store.dart';
import 'treatment_details.dart';

/// Care planning stored in the patient dossier.
class CarePlan {
  CarePlan(this.store);
  final AppStore store;
  String newId() => List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  void requirePatient() {
    if (store.role != 'patient') throw StateError('Accès refusé');
  }

  Future<void> edit(
    String key,
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>>) change,
  ) => store.editList(key, (rows) {
    requirePatient();
    return change(rows);
  });

  Future<void> initialize() async {
    requirePatient();
    for (final key in ['treatments', 'reminders']) {
      final ids = <String>{};
      final needsIds = store
          .list(key)
          .any(
            (r) =>
                r['id'] is! String ||
                (r['id'] as String).isEmpty ||
                !ids.add(r['id'] as String),
          );
      if (needsIds) {
        await edit(key, (rows) {
          final seen = <String>{};
          return [
            for (final r in rows)
              {
                ...r,
                'id':
                    r['id'] is String &&
                        (r['id'] as String).isNotEmpty &&
                        seen.add(r['id'] as String)
                    ? r['id']
                    : newId(),
              },
          ];
        });
      }
    }
  }

  String title(Map<String, dynamic> row) =>
      (row['title'] ?? row['name'] ?? row['text'] ?? '').toString();
  bool configured(Map<String, dynamic> row) =>
      RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$')
          .hasMatch(row['time']?.toString() ?? '') &&
      ['daily', 'weekdays', 'once'].contains(row['recurrence']);
  void replace(
    List<Map<String, dynamic>> rows,
    String? id,
    Map<String, dynamic> Function(Map<String, dynamic>) build,
  ) {
    if (id == null) {
      rows.add(
        build({'id': newId(), 'date': DateTime.now().toIso8601String()}),
      );
    } else {
      final i = rows.indexWhere((r) => r['id'] == id);
      if (i < 0) throw StateError('Élément introuvable');
      rows[i] = build(rows[i]);
    }
  }

  Future<void> saveTreatment({
    String? id,
    required String name,
    required String dosage,
    required bool active,
    Map<String, String>? details,
  }) => edit('treatments', (rows) {
    if (details != null) validateTreatmentDetails(details);
    if (name.trim().isEmpty ||
        dosage.trim().isEmpty ||
        name.length > 200 ||
        dosage.length > 1000) {
      throw ArgumentError('Nom et posologie prescrite requis');
    }
    replace(
      rows,
      id,
      (r) => {
        ...r,
        'name': name.trim(),
        'dosage': dosage.trim(),
        'text': '${name.trim()} · ${dosage.trim()}',
        'active': active,
        if (details != null)
          'details': {for (final e in details.entries) e.key: e.value.trim()},
      },
    );
    return rows;
  });

  Future<void> saveReminder({
    String? id,
    required String title,
    required String time,
    required String recurrence,
    String? treatmentId,
    required bool enabled,
  }) => edit('reminders', (rows) {
    if (title.trim().isEmpty ||
        title.length > 200 ||
        !RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time) ||
        !['daily', 'weekdays', 'once'].contains(recurrence)) {
      throw ArgumentError('Libellé, heure et récurrence valides requis');
    }
    if (treatmentId != null &&
        !store
            .list('treatments')
            .any((t) => t['id'] == treatmentId && t['active'] != false)) {
      throw ArgumentError('Traitement actif requis');
    }
    replace(
      rows,
      id,
      (r) => {
        ...r, 'title': title.trim(), 'text': title.trim(),
        'time': time, 'recurrence': recurrence, 'treatmentId': treatmentId,
        'enabled': enabled,
        if (recurrence == 'once' &&
            (r['recurrence'] != recurrence ||
                r['time'] != time ||
                r['enabled'] == false))
          'scheduleDate': DateTime.now().toIso8601String(),
        // Keep today's completion and history when editing the schedule.
      },
    );
    return rows;
  });

  Future<void> remove(String key, String id) => edit(key, (rows) {
    if (!['reminders', 'treatments'].contains(key)) {
      throw ArgumentError('Collection invalide');
    }
    if (key == 'treatments' &&
        store.list('reminders').any((r) => r['treatmentId'] == id)) {
      throw StateError(
        'Détachez les rappels de ce traitement avant de le supprimer',
      );
    }
    if (!rows.any((r) => r['id'] == id)) {
      throw StateError('Élément introuvable');
    }
    return rows.where((r) => r['id'] != id).toList();
  });

  Future<void> record(String id, String status, {DateTime? at}) =>
      edit('reminders', (rows) {
        if (!['taken', 'skipped'].contains(status)) {
          throw ArgumentError('Statut invalide');
        }
        final i = rows.indexWhere((r) => r['id'] == id);
        if (i < 0 || rows[i]['enabled'] == false || !configured(rows[i])) {
          throw StateError('Rappel inactif ou incomplet');
        }
        final now = at ?? DateTime.now();
        final day = now.toIso8601String().substring(0, 10);
        if (rows[i]['completedDate'] == day ||
            (rows[i]['recurrence'] == 'weekdays' && now.weekday > 5)) {
          throw StateError('Aucune prise à enregistrer pour cette date');
        }
        rows[i] = {
          ...rows[i],
          'completedDate': day,
          'enabled': rows[i]['recurrence'] == 'once' ? false : true,
          'history': [
            ...(rows[i]['history'] as List? ?? []),
            {'at': now.toIso8601String(), 'status': status},
          ],
        };
        return rows;
      });
}

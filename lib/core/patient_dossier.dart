import 'dossier_declarations.dart';

import 'dart:convert';

import 'auth_service.dart';

/// Converts the existing screen data to the patient dossier API contract.
class PatientDossier {
  static const collectionKeys = [
    'treatments',
    'reminders',
    'documents',
    'reminderEvents',
    'measures',
    'questions',
    'requests',
    'preferences',
  ];
  static bool preferenceKey(String key) =>
      (const [
            'language',
            'historyContext',
            'noKnownDiseases',
            'additionalHistoryMigrated',
          ].contains(key) ||
          dossierDeclarations.values.any((d) => d.key == key)) ||
      key.startsWith('selection:/consent:') ||
      key.startsWith('selection:/tracking-settings:') ||
      key.startsWith('form:/patient/') ||
      const [
        'form:/general-info',
        'form:/history-allergies',
        'form:/tracking-settings',
        'form:/treatments-setup',
        'form:/documents-onboarding',
        'form:/consent',
      ].contains(key);

  static List collection(Map data, String key) => key == 'preferences'
      ? [
          {
            for (final entry in data.entries)
              if (preferenceKey(entry.key as String)) entry.key: entry.value,
          },
        ]
      : data[key] as List? ?? [];
  static const diseaseCodes = {
    'Diabète': 'diabetes',
    'Hypertension': 'hypertension',
    'Asthme': 'asthma',
  };
  static const profileFields = {
    'Nom complet': 'full_name',
    'Téléphone': 'phone',
    'Adresse': 'address',
    'Sexe': 'sex',
    'Groupe sanguin': 'blood_group',
    'Taille (cm)': 'height_cm',
    'Poids (kg)': 'weight_kg',
    'Date de naissance': 'birth_date',
  };
  static const historyKeys = [
    'record:Antécédents familiaux',
    'record:Allergies',
    'record:Chirurgies / hospitalisations',
    'record:Antécédents médicaux',
    'record:Autres maladies',
  ];

  static Map<String, dynamic> profile(Map data) {
    final source = data['patientProfile'] as Map? ?? {};
    return {
      for (final entry in profileFields.entries)
        if (source.containsKey(entry.key))
          entry.value: profileValue(entry.value, source[entry.key]),
      'onboarding_route': data['onboardingRoute'] ?? '',
      'tracking_details': data['trackingDetails'] ?? {},
    };
  }

  static dynamic profileValue(String key, dynamic value) {
    final text = (value ?? '').toString().trim();
    if (key == 'birth_date') {
      if (text.isEmpty) return null;
      final parts = text.split('/');
      if (parts.length != 3) {
        throw const AuthFailure(
          'Date invalide. Utilisez JJ/MM/AAAA.',
          'استخدم يوم/شهر/سنة.',
        );
      }
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    }
    if (key == 'height_cm' || key == 'weight_kg') {
      return text.isEmpty ? null : text.replaceAll(',', '.');
    }
    return text;
  }

  static String historyLabel(Map record) {
    final label =
        (record['allergen'] ??
                record['name'] ??
                record['disease'] ??
                record['text'] ??
                'Antécédent')
            .toString();
    // Keep the full note while respecting the API's 200-character summary.
    return String.fromCharCodes(label.runes.take(200));
  }

  static List<Map<String, dynamic>> history(Map data) => [
    for (final key in historyKeys)
      for (final record in data[key] as List? ?? [])
        {
          if (record['serverHistoryId'] != null)
            'id': record['serverHistoryId'],
          'kind': key == historyKeys[1]
              ? 'allergy'
              : key == 'record:Autres maladies'
              ? 'other'
              : key == 'record:Chirurgies / hospitalisations'
              ? 'surgery'
              : 'history',
          'label': historyLabel(record as Map),
          'note': record['text'] ?? '',
          if (record['serverHistory'] is Map)
            ...Map<String, dynamic>.from(record['serverHistory'] as Map),
          'details': {'collection': key, 'record': record},
        },
  ];

  static Map<String, dynamic> changes(Map before, Map after) => {
    'revision': before['dossierRevision'],
    if (collectionKeys.any(
      (key) =>
          jsonEncode(collection(before, key)) !=
          jsonEncode(collection(after, key)),
    ))
      'collections': {
        for (final key in collectionKeys)
          if (jsonEncode(collection(before, key)) !=
              jsonEncode(collection(after, key)))
            key: collection(after, key),
      },
    if (jsonEncode(profile(before)) != jsonEncode(profile(after)))
      'profile': profile(after),
    if (diseaseCodes.keys.any(
      (name) =>
          before['selection:/diseases:$name'] !=
          after['selection:/diseases:$name'],
    ))
      'diseases': [
        for (final entry in diseaseCodes.entries)
          if (after['selection:/diseases:${entry.key}'] == true) entry.value,
      ],
    if (jsonEncode(history(before)) != jsonEncode(history(after)))
      'history': history(after),
  };

  static Map<String, dynamic> merge(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final serverProfile = Map<String, dynamic>.from(remote['profile'] as Map);
    final diseases = remote['diseases'] as List;
    final records = remote['history'] as List;
    final patientProfile = <String, dynamic>{};
    for (final entry in profileFields.entries) {
      final value = serverProfile[entry.value];
      var text = value?.toString() ?? '';
      if (entry.value == 'birth_date' && text.isNotEmpty) {
        text = text.split('-').reversed.join('/');
      }
      patientProfile[entry.key] = text;
    }
    final result = <String, dynamic>{
      ...local,
      for (final key in collectionKeys)
        if (key != 'preferences' &&
            (remote['collections'] as Map? ?? {}).containsKey(key))
          key: remote['collections'][key],
      if ((remote['collections']?['preferences'] as List? ?? []).isNotEmpty)
        for (final entry
            in (remote['collections']['preferences'][0] as Map).entries)
          if (preferenceKey(entry.key as String))
            entry.key as String: entry.value,
      'dossierRevision': remote['revision'],
      'patientProfile': patientProfile,
      'patientName': patientProfile['Nom complet'],
      'onboardingRoute':
          (serverProfile['onboarding_route'] as String?)?.isEmpty == false
          ? serverProfile['onboarding_route']
          : null,
      'trackingDetails': serverProfile['tracking_details'] ?? {},
      for (final entry in diseaseCodes.entries)
        'selection:/diseases:${entry.key}': diseases.contains(entry.value),
      for (final key in historyKeys) key: <Map<String, dynamic>>[],
    };
    for (final row in records) {
      final details = row['details'] as Map? ?? {};
      final key = historyKeys.contains(details['collection'])
          ? details['collection'] as String
          : row['kind'] == 'allergy'
          ? historyKeys[1]
          : row['kind'] == 'surgery'
          ? historyKeys[2]
          : row['kind'] == 'other'
          ? 'record:Autres maladies'
          : 'record:Antécédents médicaux';
      (result[key] as List).add({
        if (details['record'] is Map)
          ...Map<String, dynamic>.from(details['record'] as Map)
        else ...{
          'text': row['note'] == '' ? row['label'] : row['note'],
          'kind': row['kind'],
          'date': row['occurred_on'],
        },
        'text': (row['note'] as String?)?.isNotEmpty == true
            ? row['note']
            : row['label'],
        if (row['id'] != null) 'serverHistoryId': row['id'],
        'serverHistory': {
          for (final key in ['kind', 'label', 'note', 'occurred_on'])
            if (row.containsKey(key)) key: row[key],
        },
      });
    }
    return result;
  }

  static Future<Map<String, dynamic>> load(Map<String, dynamic> local) async {
    var remote = await AuthService.instance.dossier();
    // A missing collection has never been synced; an empty one is an explicit
    // deletion. Import only missing collections, even for an existing dossier.
    final collections = remote['collections'] as Map? ?? {};
    final imports = {
      for (final key in collectionKeys)
        if (!collections.containsKey(key) &&
            collection(local, key).isNotEmpty &&
            (key != 'preferences' ||
                (collection(local, key).first as Map).isNotEmpty))
          key: collection(local, key),
    };
    // Recover the two history sections omitted by earlier connected clients.
    // This per-account marker prevents resurrecting a later deliberate deletion.
    final preferences = (collections['preferences'] as List? ?? []);
    final serverPreferences = preferences.isNotEmpty
        ? Map<String, dynamic>.from(preferences.first as Map)
        : <String, dynamic>{};
    if (local['dossierRevision'] is int &&
        serverPreferences['additionalHistoryMigrated'] != true) {
      final existingHistory = (remote['history'] as List? ?? [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final recovered = <Map<String, dynamic>>[];
      final recoveredKeys = <String>{};
      for (final key in [
        'record:Antécédents médicaux',
        'record:Autres maladies',
      ]) {
        for (final record in local[key] as List? ?? []) {
          if (record['serverHistoryId'] != null ||
              existingHistory.any(
                (row) =>
                    (row['details'] as Map? ?? {})['collection'] == key &&
                    row['note'] == record['text'],
              )) {
            continue;
          }
          final converted = history({
            key: [record],
          }).single;
          converted.remove('id');
          recovered.add(converted);
          recoveredKeys.add(key);
        }
      }
      if (recovered.isNotEmpty) {
        remote = await AuthService.instance.dossier(
          changes: {
            'revision': remote['revision'],
            'history': [...existingHistory, ...recovered],
            'collections': {
              'preferences': [
                {
                  for (final entry in local.entries)
                    if (preferenceKey(entry.key)) entry.key: entry.value,
                  ...serverPreferences,
                  'additionalHistoryMigrated': true,
                  if (recoveredKeys.contains('record:Antécédents médicaux'))
                    'noMedicalHistory': false,
                  if (recoveredKeys.contains('record:Autres maladies'))
                    'noOtherDiseases': false,
                },
              ],
            },
          },
        );
        imports.remove('preferences');
      }
    }

    // Merge legacy account data once, preserving populated server fields.
    final hasLocal =
        (local['patientProfile'] as Map? ?? {}).isNotEmpty ||
        historyKeys.any((key) => (local[key] as List? ?? []).isNotEmpty) ||
        diseaseCodes.keys.any(
          (name) => local['selection:/diseases:$name'] == true,
        );
    if (remote['revision'] == 0 &&
        local['dossierRevision'] == null &&
        hasLocal) {
      final combined = merge(local, remote);
      final serverProfile = combined['patientProfile'] as Map;
      final oldProfile = local['patientProfile'] as Map? ?? {};
      for (final entry in oldProfile.entries) {
        if ((serverProfile[entry.key] ?? '') == '') {
          serverProfile[entry.key] = entry.value;
        }
      }
      for (final key in historyKeys) {
        final rows = combined[key] as List;
        for (final row in local[key] as List? ?? []) {
          if (!rows.any((existing) => existing['text'] == row['text'])) {
            rows.add(row);
          }
        }
      }
      for (final name in diseaseCodes.keys) {
        if (local['selection:/diseases:$name'] == true) {
          combined['selection:/diseases:$name'] = true;
        }
      }
      combined['onboardingRoute'] ??= local['onboardingRoute'];
      if ((combined['trackingDetails'] as Map).isEmpty) {
        combined['trackingDetails'] = local['trackingDetails'] ?? {};
      }
      remote = await AuthService.instance.dossier(
        changes: {
          'revision': remote['revision'],
          'profile': profile(combined),
          'history': history(combined),
          if (diseaseCodes.keys.any(
            (name) => combined['selection:/diseases:$name'] == true,
          ))
            'diseases': [
              for (final entry in diseaseCodes.entries)
                if (combined['selection:/diseases:${entry.key}'] == true)
                  entry.value,
            ],
        },
      );
    }
    if (imports.isNotEmpty) {
      remote = await AuthService.instance.dossier(
        changes: {'revision': remote['revision'], 'collections': imports},
      );
    }
    // Keep a recoverable copy of pre-integration data when the server already has a dossier.
    if (!local.containsKey('dossierLocalArchive') &&
        hasLocal &&
        local['dossierRevision'] == null) {
      local = {
        ...local,
        'dossierLocalArchive': {
          'patientProfile': local['patientProfile'],
          'trackingDetails': local['trackingDetails'],
          for (final key in historyKeys) key: local[key],
          for (final name in diseaseCodes.keys)
            'selection:/diseases:$name': local['selection:/diseases:$name'],
        },
      };
    }
    return merge(local, remote);
  }
}

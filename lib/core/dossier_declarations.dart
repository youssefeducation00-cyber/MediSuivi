/// Explicit absence declarations; an empty collection alone means unanswered.
const dossierDeclarations = <String, ({String key, String fr, String ar})>{
  'record:Allergies': (
    key: 'noKnownAllergies',
    fr: 'Aucune allergie connue',
    ar: 'لا توجد حساسية معروفة',
  ),
  'record:Antécédents médicaux': (
    key: 'noMedicalHistory',
    fr: 'Aucun antécédent médical connu',
    ar: 'لا توجد سوابق مرضية معروفة',
  ),
  'record:Antécédents familiaux': (
    key: 'noFamilyHistory',
    fr: 'Aucun antécédent familial connu',
    ar: 'لا توجد سوابق عائلية معروفة',
  ),
  'record:Chirurgies / hospitalisations': (
    key: 'noSurgicalHistory',
    fr: 'Aucune chirurgie ni hospitalisation',
    ar: 'لا توجد جراحة أو إقامة بالمستشفى',
  ),
  'record:Autres maladies': (
    key: 'noOtherDiseases',
    fr: 'Aucune autre maladie connue',
    ar: 'لا توجد أمراض أخرى معروفة',
  ),
  'treatments': (
    key: 'noCurrentTreatments',
    fr: 'Aucun traitement en cours',
    ar: 'لا يوجد علاج حالي',
  ),
};

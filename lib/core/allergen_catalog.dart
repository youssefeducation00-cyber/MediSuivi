/// Selection aid, not an exhaustive medical classification or a diagnosis.
/// Sources: https://www.nhs.uk/conditions/allergies/
/// https://www.fda.gov/food/buy-store-serve-safe-food/food-allergies-what-you-need-know
/// https://www.food.gov.uk/business-guidance/allergen-guidance-for-food-businesses
/// https://www.nhs.uk/conditions/contact-dermatitis/causes/
const allergenCatalog = <String, String>{
  'Céleri': 'الكرفس',
  'Moutarde': 'الخردل',
  'Lupin': 'الترمس',
  'Seigle': 'الجاودار',
  'Orge': 'الشعير',
  'Avoine': 'الشوفان',
  'Noix du Brésil': 'الجوز البرازيلي',
  'Noix de pécan': 'جوز البقان',
  'Noix de macadamia': 'المكاديميا',
  'Latex': 'اللاتكس',
  'Nickel': 'النيكل',
  'Cobalt': 'الكوبالت',
  'Parfums / cosmétiques (à préciser)': 'عطور / مستحضرات تجميل (يرجى التحديد)',
  'Lait': 'الحليب',
  'Œufs': 'البيض',
  'Arachides': 'الفول السوداني',
  'Fruits à coque': 'المكسرات',
  'Amandes': 'اللوز',
  'Noisettes': 'البندق',
  'Noix': 'الجوز',
  'Noix de cajou': 'الكاجو',
  'Pistaches': 'الفستق',
  'Poissons': 'الأسماك',
  'Crustacés': 'القشريات',
  'Mollusques': 'الرخويات',
  'Blé': 'القمح',
  'Soja': 'الصويا',
  'Sésame': 'السمسم',
  'Pollens d’arbres': 'حبوب لقاح الأشجار',
  'Pollens de graminées': 'حبوب لقاح الأعشاب',
  'Acariens': 'عث الغبار',
  'Chats': 'القطط',
  'Chiens': 'الكلاب',
  'Piqûres d’abeilles': 'لسعات النحل',
  'Piqûres de guêpes': 'لسعات الدبابير',
  'Médicament (à préciser)': 'دواء (يرجى التحديد)',
  'Autre allergène (à préciser)': 'مسبب حساسية آخر (يرجى التحديد)',
};

String normalizeAllergen(String value) {
  var result = value.toLowerCase();
  for (final group in [
    'àâä:a',
    'éèêë:e',
    'îï:i',
    'ôö:o',
    'ùûü:u',
    'ç:c',
    'œ:oe',
    'أإآ:ا',
  ]) {
    final parts = group.split(':');
    for (final rune in parts.first.runes) {
      result = result.replaceAll(String.fromCharCode(rune), parts.last);
    }
  }
  return result.trim();
}

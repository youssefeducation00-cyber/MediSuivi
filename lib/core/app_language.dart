import 'app_store.dart';
import 'ar_catalog.dart';
import 'auth_service.dart';

bool get isArabic => AppStore.instance.data['language'] == 'ar';
String tr(String fr, String ar) => isArabic ? ar : fr;
String tx(String? text) => isArabic ? arabicText(text ?? '') : text ?? '';
String uiError(Object error) => error is AuthFailure
    ? tr(error.fr, error.ar)
    : error is StateError
    ? tx(error.message.toString())
    : tx('Échec de l’opération. Réessayez.');
String diseaseLabel(String disease) => !isArabic
    ? disease
    : const {
            'Tout': 'الكل',
            'Diabète': 'السكري',
            'Hypertension': 'ارتفاع ضغط الدم',
            'Asthme': 'الربو',
          }[disease] ??
          disease;
String metricLabel(String metric) => !isArabic
    ? metric
    : const {
            'Glycémie': 'سكر الدم',
            'Systolique': 'الضغط الانقباضي',
            'Diastolique': 'الضغط الانبساطي',
            'Fréquence cardiaque': 'معدل ضربات القلب',
            'Crises': 'النوبات',
            'Prises du traitement': 'مرات تناول العلاج',
            'Débit expiratoire de pointe': 'ذروة تدفق الزفير',
          }[metric] ??
          metric;

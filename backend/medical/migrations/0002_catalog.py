from django.db import migrations


def seed(apps, schema_editor):
    Disease = apps.get_model('medical', 'Disease')
    Indicator = apps.get_model('medical', 'Indicator')
    catalog = [
        ('diabetes', 'Diabète', 'السكري', [
            ('glucose', 'Glycémie', 'سكر الدم', ['g/L', 'mg/dL', 'mmol/L'], False, False)]),
        ('hypertension', 'Hypertension', 'ارتفاع ضغط الدم', [
            ('systolic', 'Systolique', 'الضغط الانقباضي', ['mmHg'], False, False),
            ('diastolic', 'Diastolique', 'الضغط الانبساطي', ['mmHg'], False, False),
            ('heart-rate', 'Fréquence cardiaque', 'معدل ضربات القلب', ['bpm'], False, False)]),
        ('asthma', 'Asthme', 'الربو', [
            ('attacks', 'Crises', 'النوبات', ['nombre'], True, False),
            ('treatment-intakes', 'Prises du traitement', 'جرعات العلاج', ['nombre'], True, False),
            ('peak-flow', 'Débit expiratoire de pointe', 'ذروة تدفق الزفير', ['L/min'], False, True)]),
    ]
    for code, fr, ar, indicators in catalog:
        disease, _ = Disease.objects.get_or_create(code=code, defaults={'name_fr': fr, 'name_ar': ar})
        for code, fr, ar, units, count, prescribed in indicators:
            Indicator.objects.get_or_create(code=code, defaults={'disease': disease, 'name_fr': fr, 'name_ar': ar,
                'allowed_units': units, 'is_count': count, 'requires_prescription': prescribed})


class Migration(migrations.Migration):
    dependencies = [('medical', '0001_initial')]
    operations = [migrations.RunPython(seed, migrations.RunPython.noop)]

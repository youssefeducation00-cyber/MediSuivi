from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [('knowledge', '0001_initial')]
    operations = [migrations.AddField(model_name='faqentry', name='synonyms', field=models.JSONField(default=list, blank=True))]

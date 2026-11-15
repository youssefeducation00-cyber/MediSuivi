from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [('questions', '0001_initial')]
    operations = [
        migrations.AddField(model_name='question', name='ai_assistance_consent', field=models.BooleanField(default=False)),
        migrations.AddField(model_name='question', name='shared_snapshot', field=models.JSONField(default=dict, blank=True)),
        migrations.AddField(model_name='question', name='client_request_id', field=models.UUIDField(null=True, blank=True)),
        migrations.AddField(model_name='question', name='submission_fingerprint', field=models.CharField(max_length=64, blank=True)),
        migrations.AddConstraint(model_name='question', constraint=models.UniqueConstraint(fields=('patient', 'client_request_id'), name='unique_patient_submission')),
    ]

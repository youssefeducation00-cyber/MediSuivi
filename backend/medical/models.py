import uuid
from django.conf import settings
from django.db import models
from django.core.validators import MinValueValidator


class PatientProfile(models.Model):
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='patient_profile')
    full_name = models.CharField(max_length=200, blank=True)
    phone = models.CharField(max_length=40, blank=True)
    address = models.CharField(max_length=500, blank=True)
    dossier_revision = models.PositiveIntegerField(default=0)
    onboarding_route = models.CharField(max_length=40, blank=True)
    tracking_details = models.JSONField(default=dict, blank=True)
    birth_date = models.DateField(null=True, blank=True)
    sex = models.CharField(max_length=20, blank=True)
    blood_group = models.CharField(max_length=10, blank=True)
    height_cm = models.DecimalField(max_digits=5, decimal_places=2, null=True, blank=True, validators=[MinValueValidator(1)])
    weight_kg = models.DecimalField(max_digits=6, decimal_places=2, null=True, blank=True, validators=[MinValueValidator(1)])


class Disease(models.Model):
    code = models.SlugField(unique=True)
    name_fr = models.CharField(max_length=100)
    name_ar = models.CharField(max_length=100)

    def __str__(self):
        return self.name_fr


class DossierCollection(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    key = models.CharField(max_length=40)
    records = models.JSONField(default=list)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['patient', 'key'], name='unique_dossier_collection')]


class PatientDisease(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    disease = models.ForeignKey(Disease, on_delete=models.PROTECT)
    diagnosed_on = models.DateField(null=True, blank=True)
    subtype = models.CharField(max_length=60, blank=True)
    active = models.BooleanField(default=True)
    peak_flow_prescribed = models.BooleanField(default=False)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['patient', 'disease'], name='unique_patient_disease')]


class Indicator(models.Model):
    disease = models.ForeignKey(Disease, on_delete=models.PROTECT, related_name='indicators')
    code = models.SlugField(unique=True)
    name_fr = models.CharField(max_length=100)
    name_ar = models.CharField(max_length=100)
    allowed_units = models.JSONField(default=list)
    is_count = models.BooleanField(default=False)
    requires_prescription = models.BooleanField(default=False)


class Measurement(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    disease = models.ForeignKey(Disease, on_delete=models.PROTECT)
    measured_at = models.DateTimeField(db_index=True)
    context = models.CharField(max_length=50, blank=True)
    symptoms = models.TextField(blank=True, max_length=4000)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-measured_at', '-created_at']
        indexes = [models.Index(fields=['patient', 'disease', 'measured_at'])]


class MeasurementValue(models.Model):
    measurement = models.ForeignKey(Measurement, on_delete=models.CASCADE, related_name='values')
    indicator = models.ForeignKey(Indicator, on_delete=models.PROTECT)
    value = models.DecimalField(max_digits=12, decimal_places=4)
    unit = models.CharField(max_length=20)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=['measurement', 'indicator'], name='unique_measurement_indicator'),
            models.CheckConstraint(condition=models.Q(value__gte=0), name='nonnegative_measurement'),
        ]


class HealthHistory(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    kind = models.CharField(max_length=20, choices=[('allergy', 'Allergie'), ('history', 'Antécédent'),
                           ('surgery', 'Chirurgie'), ('other', 'Autre')])
    details = models.JSONField(default=dict, blank=True)
    label = models.CharField(max_length=200)
    note = models.TextField(blank=True, max_length=4000)
    occurred_on = models.DateField(null=True, blank=True)


class Treatment(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    disease = models.ForeignKey(Disease, on_delete=models.PROTECT, null=True, blank=True)
    name = models.CharField(max_length=200)
    dosage = models.CharField(max_length=120)
    instructions = models.TextField(blank=True, max_length=4000)
    starts_on = models.DateField(null=True, blank=True)
    ends_on = models.DateField(null=True, blank=True)
    active = models.BooleanField(default=True)


class Reminder(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    treatment = models.ForeignKey(Treatment, on_delete=models.SET_NULL, null=True, blank=True)
    label = models.CharField(max_length=200)
    time = models.TimeField()
    weekdays = models.JSONField(default=list)
    timezone = models.CharField(max_length=64, default='Africa/Casablanca')
    enabled = models.BooleanField(default=True)


def private_upload(instance, filename):
    from pathlib import Path
    return f'documents/{instance.patient_id}/{uuid.uuid4()}{Path(filename).suffix.lower()}'


class Document(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    label = models.CharField(max_length=200)
    kind = models.CharField(max_length=20, choices=[('prescription', 'Ordonnance'), ('lab', 'Analyse'), ('report', 'Compte rendu')])
    file = models.FileField(upload_to=private_upload)
    uploaded_at = models.DateTimeField(auto_now_add=True)

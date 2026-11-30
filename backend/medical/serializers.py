from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from django.db import transaction
from django.utils import timezone
from rest_framework import serializers
from .models import (PatientProfile, Disease, PatientDisease, Indicator, Measurement, MeasurementValue,
                     HealthHistory, Treatment, Reminder, Document)


class PatientProfileSerializer(serializers.ModelSerializer):
    class Meta:
        model = PatientProfile
        exclude = ['user']
        read_only_fields = ['id', 'dossier_revision']

    def validate_birth_date(self, value):
        if value and value > timezone.localdate():
            raise serializers.ValidationError('Date future interdite.')
        return value


class DiseaseSerializer(serializers.ModelSerializer):
    class Meta:
        model = Disease
        fields = '__all__'


class IndicatorSerializer(serializers.ModelSerializer):
    class Meta:
        model = Indicator
        fields = '__all__'


class PatientDiseaseSerializer(serializers.ModelSerializer):
    class Meta:
        model = PatientDisease
        exclude = ['patient']
        read_only_fields = ['id']
        validators = []

    def validate(self, attrs):
        disease = attrs.get('disease', getattr(self.instance, 'disease', None))
        if PatientDisease.objects.filter(patient=self.context['request'].user, disease=disease).exclude(pk=getattr(self.instance, 'pk', None)).exists():
            raise serializers.ValidationError('Maladie déjà associée.')
        if attrs.get('diagnosed_on') and attrs['diagnosed_on'] > timezone.localdate():
            raise serializers.ValidationError('Date future interdite.')
        peak_prescribed = attrs.get('peak_flow_prescribed', getattr(self.instance, 'peak_flow_prescribed', False))
        if peak_prescribed and disease.code != 'asthma':
            raise serializers.ValidationError('Débit expiratoire réservé au suivi asthme.')
        return attrs


class MeasurementValueSerializer(serializers.ModelSerializer):
    name_fr = serializers.CharField(source='indicator.name_fr', read_only=True)
    name_ar = serializers.CharField(source='indicator.name_ar', read_only=True)
    class Meta:
        model = MeasurementValue
        fields = ['indicator', 'name_fr', 'name_ar', 'value', 'unit']


class MeasurementSerializer(serializers.ModelSerializer):
    values = MeasurementValueSerializer(many=True)

    class Meta:
        model = Measurement
        exclude = ['patient']
        read_only_fields = ['id', 'created_at']

    def validate(self, attrs):
        if attrs['measured_at'] > timezone.now():
            raise serializers.ValidationError('La date de mesure ne peut pas être future.')
        association = PatientDisease.objects.filter(patient=self.context['request'].user, disease=attrs['disease'], active=True).first()
        if not association:
            raise serializers.ValidationError('Maladie non associée au patient.')
        values = attrs['values']
        if not values:
            raise serializers.ValidationError('Au moins une valeur requise.')
        seen = set()
        for row in values:
            indicator, value = row['indicator'], row['value']
            if indicator.pk in seen or indicator.disease_id != attrs['disease'].pk:
                raise serializers.ValidationError('Indicateur dupliqué ou incompatible avec la maladie.')
            seen.add(indicator.pk)
            if row['unit'] not in indicator.allowed_units:
                raise serializers.ValidationError('Unité non autorisée.')
            if not value.is_finite() or (indicator.is_count and (value < 0 or value != value.to_integral_value())) or (not indicator.is_count and value <= 0):
                raise serializers.ValidationError('Valeur numérique positive requise ; compteurs entiers positifs ou nuls.')
            if indicator.requires_prescription and not association.peak_flow_prescribed:
                raise serializers.ValidationError('Débit expiratoire : prescription déclarée requise.')
        required = set(Indicator.objects.filter(disease=attrs['disease'], requires_prescription=False).values_list('pk', flat=True))
        if not required.issubset(seen):
            raise serializers.ValidationError('Tous les indicateurs obligatoires doivent être renseignés.')
        if association.peak_flow_prescribed and attrs['disease'].code == 'asthma':
            required_peak = set(Indicator.objects.filter(disease=attrs['disease'], requires_prescription=True).values_list('pk', flat=True))
            if not required_peak.issubset(seen):
                raise serializers.ValidationError('Débit expiratoire requis si déclaré prescrit.')
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        values = validated_data.pop('values')
        measurement = Measurement.objects.create(**validated_data)
        MeasurementValue.objects.bulk_create([MeasurementValue(measurement=measurement, **row) for row in values])
        return measurement


class HealthHistorySerializer(serializers.ModelSerializer):
    class Meta:
        model = HealthHistory
        exclude = ['patient']
        read_only_fields = ['id']

    def validate_occurred_on(self, value):
        if value and value > timezone.localdate():
            raise serializers.ValidationError('Date future interdite.')
        return value


class TreatmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Treatment
        exclude = ['patient']
        read_only_fields = ['id']

    def validate(self, attrs):
        start = attrs.get('starts_on', getattr(self.instance, 'starts_on', None))
        end = attrs.get('ends_on', getattr(self.instance, 'ends_on', None))
        if start and end and end < start:
            raise serializers.ValidationError('Fin antérieure au début.')
        return attrs


class ReminderSerializer(serializers.ModelSerializer):
    weekdays = serializers.JSONField(required=True)
    class Meta:
        model = Reminder
        exclude = ['patient']
        read_only_fields = ['id']

    def validate_treatment(self, value):
        if value and value.patient_id != self.context['request'].user.pk:
            raise serializers.ValidationError('Traitement non autorisé.')
        return value

    def validate_weekdays(self, value):
        if not isinstance(value, list) or not value or any(type(day) is not int or day not in range(7) for day in value) or len(set(value)) != len(value):
            raise serializers.ValidationError('Liste de jours uniques de 0 (lundi) à 6 (dimanche) requise.')
        return value

    def validate_timezone(self, value):
        try:
            ZoneInfo(value)
        except (ZoneInfoNotFoundError, ValueError):
            raise serializers.ValidationError('Fuseau horaire inconnu.')
        return value


class DocumentSerializer(serializers.ModelSerializer):
    file = serializers.FileField(write_only=True)

    class Meta:
        model = Document
        exclude = ['patient']
        read_only_fields = ['id', 'uploaded_at']

    def validate_file(self, value):
        from pathlib import Path
        if value.size > 10 * 1024 * 1024:
            raise serializers.ValidationError('Fichier limité à 10 Mo.')
        header = value.read(16)
        value.seek(0)
        suffix = Path(value.name).suffix.lower()
        valid = ((suffix == '.pdf' and header.startswith(b'%PDF-')) or
                 (suffix in ['.jpg', '.jpeg'] and header.startswith(b'\xff\xd8\xff')) or
                 (suffix == '.png' and header.startswith(b'\x89PNG\r\n\x1a\n')))
        if not valid:
            raise serializers.ValidationError('PDF, JPEG ou PNG valide requis.')
        from .file_security import scan_upload
        scan_upload(value)
        return value

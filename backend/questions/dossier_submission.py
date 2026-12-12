"""Consent-scoped, immutable copies of selected patient dossier records.

The browser sends indices and a revision, never a trusted medical answer or an
arbitrary path. The patient row lock serializes selection against dossier edits.
"""
import base64
import binascii
import copy
import hashlib
import json
from decimal import Decimal, InvalidOperation
from pathlib import Path
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import transaction
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import serializers
from rest_framework.exceptions import APIException
from accounts.models import User
from medical.models import Disease, DossierCollection, Indicator, PatientDisease, PatientProfile, HealthHistory
from medical.serializers import DocumentSerializer
from .models import Question, WorkflowEvent


class Conflict(APIException):
    status_code = 409
    default_detail = 'Le dossier a changé. Actualisez-le avant de sélectionner les pièces à partager.'


def document_content(row):
    raw = row.get('fileBase64') or row.get('imageBase64')
    if not isinstance(raw, str):
        raise serializers.ValidationError('Réimportez le document : seul son ancien nom est disponible.')
    try:
        content = base64.b64decode(raw, validate=True)
    except (ValueError, binascii.Error):
        raise serializers.ValidationError('Document illisible.') from None
    name = Path(str(row.get('text') or 'document')).name
    if not Path(name).suffix:
        name += '.png' if content.startswith(b'\x89PNG') else '.jpg' if content.startswith(b'\xff\xd8\xff') else '.pdf'
    upload = SimpleUploadedFile(name, content)
    DocumentSerializer().validate_file(upload)
    return upload.name, content


def validate_measurement(row, disease):
    if row.get('disease', 'Diabète') != disease.name_fr:
        raise serializers.ValidationError('Une mesure sélectionnée appartient à une autre pathologie.')
    raw_date = row.get('date')
    try:
        date = parse_datetime(raw_date) if isinstance(raw_date, str) else None
    except (ValueError, TypeError):
        date = None
    if date is None:
        raise serializers.ValidationError('Date de mesure invalide.')
    if timezone.is_naive(date):
        date = timezone.make_aware(date)
    if date > timezone.now():
        raise serializers.ValidationError('Une mesure future ne peut pas être jointe.')
    values = row.get('values')
    if not isinstance(values, dict) and disease.code == 'diabetes':
        values = {'Glycémie': {'value': row.get('value'), 'unit': row.get('unit', 'g/L')}}
    if not isinstance(values, dict):
        raise serializers.ValidationError('Valeurs de mesure invalides.')
    indicators = {indicator.name_fr: indicator for indicator in Indicator.objects.filter(disease=disease)}
    required = {name for name, indicator in indicators.items() if not indicator.requires_prescription}
    if disease.code == 'asthma' and row.get('peakPrescribed') is True:
        required.update(name for name, indicator in indicators.items() if indicator.requires_prescription)
    if not required.issubset(values):
        raise serializers.ValidationError('Des indicateurs obligatoires sont absents de la mesure.')
    for name, value in values.items():
        indicator = indicators.get(name)
        if indicator is None or not isinstance(value, dict) or value.get('unit') not in indicator.allowed_units:
            raise serializers.ValidationError('Indicateur ou unité non autorisé.')
        try:
            number = Decimal(str(value.get('value')))
        except (InvalidOperation, ValueError):
            raise serializers.ValidationError('Valeur numérique requise.') from None
        if not number.is_finite() or (indicator.is_count and (number < 0 or number != number.to_integral_value())) or (not indicator.is_count and number <= 0):
            raise serializers.ValidationError('Valeur de mesure invalide.')
        if indicator.requires_prescription and row.get('peakPrescribed') is not True:
            raise serializers.ValidationError('Débit expiratoire : prescription déclarée requise.')
    for label in ['context', 'symptoms', 'note']:
        if not isinstance(row.get(label, ''), str) or len(row.get(label, '')) > 4000:
            raise serializers.ValidationError('Contexte de mesure invalide.')


class DossierSubmissionSerializer(serializers.Serializer):
    client_request_id = serializers.UUIDField()
    dossier_revision = serializers.IntegerField(min_value=0)
    disease = serializers.SlugField()
    text = serializers.CharField(max_length=4000)
    language = serializers.ChoiceField(choices=['fr', 'ar'])
    consent = serializers.BooleanField()
    ai_assistance_consent = serializers.BooleanField(default=False)
    specialty_sharing_consent = serializers.BooleanField(default=False)
    share_patient_context = serializers.BooleanField(default=False)
    measurement_indices = serializers.ListField(child=serializers.IntegerField(min_value=0), max_length=100, default=list)
    document_indices = serializers.ListField(child=serializers.IntegerField(min_value=0), max_length=10, default=list)

    @transaction.atomic
    def create(self, values):
        patient = User.objects.select_for_update().get(pk=self.context['request'].user.pk)
        from accounts.authentication import require_active
        require_active(patient)
        if not values['consent']:
            raise serializers.ValidationError('Consentement explicite requis.')
        fingerprint_values = values.copy()
        if not fingerprint_values['specialty_sharing_consent']:
            fingerprint_values.pop('specialty_sharing_consent')
        serialized = json.dumps(fingerprint_values, sort_keys=True, default=str, ensure_ascii=False)
        fingerprint = hashlib.sha256(serialized.encode('utf-8')).hexdigest()
        existing = Question.objects.filter(patient=patient, client_request_id=values['client_request_id']).first()
        if existing:
            if existing.submission_fingerprint != fingerprint:
                raise Conflict('Cette soumission a déjà été utilisée pour une autre version. Préparez une nouvelle demande.')
            return existing
        profile = PatientProfile.objects.filter(user=patient).first()
        if profile is None or profile.dossier_revision != values['dossier_revision']:
            raise Conflict()
        disease = Disease.objects.filter(code=values['disease']).first()
        if disease is None or not PatientDisease.objects.filter(patient=patient, disease=disease, active=True).exists():
            raise serializers.ValidationError('Maladie non associée à votre dossier.')
        snapshot = {}
        if values['share_patient_context']:
            today = timezone.localdate()
            birth = profile.birth_date
            preferences = DossierCollection.objects.filter(patient=patient, key='preferences').first()
            preference = preferences.records[0] if preferences and preferences.records else {}
            treatments = DossierCollection.objects.filter(patient=patient, key='treatments').first()
            snapshot['patient_context'] = {
                'age': today.year - birth.year - ((today.month, today.day) < (birth.month, birth.day)) if birth else None,
                'sex': profile.sex,
                'no_known_allergies': preference.get('noKnownAllergies') is True
                    and not HealthHistory.objects.filter(patient=patient, kind='allergy').exists(),
                'history': list(HealthHistory.objects.filter(patient=patient).values('kind', 'label', 'note')),
                'treatments': copy.deepcopy(treatments.records) if treatments else [],
            }
        for key, index_key in [('measures', 'measurement_indices'), ('documents', 'document_indices')]:
            indices = values[index_key]
            if len(set(indices)) != len(indices):
                raise serializers.ValidationError('Une pièce ne peut être sélectionnée deux fois.')
            collection = DossierCollection.objects.filter(patient=patient, key=key).first()
            records = collection.records if collection else []
            if any(index >= len(records) for index in indices):
                raise Conflict()
            snapshot[key] = [copy.deepcopy(records[index]) for index in indices]
        for measure in snapshot['measures']:
            validate_measurement(measure, disease)
        snapshot['measures'] = [{key: row[key] for key in [
            'disease', 'date', 'values', 'value', 'unit', 'context', 'symptoms', 'note', 'peakPrescribed'] if key in row}
            for row in snapshot['measures']]
        total = 0
        for document in snapshot['documents']:
            _, content = document_content(document)
            total += len(content)
        snapshot['documents'] = [{'text': row.get('text', 'Document'), 'size': row.get('size'),
            'fileBase64': row.get('fileBase64') or row.get('imageBase64')} for row in snapshot['documents']]
        if total > 20 * 1024 * 1024:
            raise serializers.ValidationError('Les pièces jointes sont limitées à 20 Mo par demande.')
        question = Question.objects.create(patient=patient, disease=disease, text=values['text'], language=values['language'],
            consent=True, ai_assistance_consent=values['ai_assistance_consent'], consent_at=timezone.now(), shared_snapshot=snapshot,
            client_request_id=values['client_request_id'], submission_fingerprint=fingerprint,
            specialty_sharing_consent=values['specialty_sharing_consent'])
        WorkflowEvent.objects.create(question=question, actor=patient, action='submit', status='submitted')
        return question

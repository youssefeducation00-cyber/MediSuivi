"""Atomic patient dossier used by the Flutter client."""
import json
from django.db import transaction
from rest_framework import serializers, status
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import extend_schema
from accounts.models import User
from accounts.permissions import IsPatient
from .models import PatientProfile, PatientDisease, Disease, HealthHistory, DossierCollection
from .serializers import PatientProfileSerializer, HealthHistorySerializer


class DossierHistorySerializer(HealthHistorySerializer):
    id = serializers.IntegerField(min_value=1, required=False)


class DossierRevisionSerializer(serializers.Serializer):
    revision = serializers.IntegerField(min_value=0)


class DossierWriteSerializer(DossierRevisionSerializer):
    profile = PatientProfileSerializer(required=False)
    diseases = serializers.ListField(child=serializers.SlugField(), allow_empty=True, required=False)
    history = DossierHistorySerializer(many=True, required=False)
    collections = serializers.DictField(
        child=serializers.ListField(child=serializers.DictField()), required=False)

    def validate_collections(self, value):
        allowed = {'treatments', 'reminders', 'documents', 'reminderEvents',
                   'measures', 'questions', 'requests', 'preferences'}
        if set(value) - allowed:
            raise serializers.ValidationError('Collection invalide.')
        if len(json.dumps(value).encode('utf-8')) > 24 * 1024 * 1024:
            raise serializers.ValidationError('Documents trop volumineux. Réduisez la taille des images.')
        # Apply the same type/signature/scanner checks to embedded documents as
        # multipart uploads. Historical name-only references remain readable.
        from questions.dossier_submission import document_content
        for row in value.get('documents', []):
            if row.get('fileBase64') is not None or row.get('imageBase64') is not None:
                document_content(row)
        return value

    def validate(self, attrs):
        patient = self.context['request'].user
        collections = {row.key: row.records for row in DossierCollection.objects.filter(patient=patient)}
        collections.update(attrs.get('collections', {}))
        records = collections.get('preferences', [])
        if len(records) > 1:
            raise serializers.ValidationError({'collections': 'Une seule entrée de préférences est autorisée.'})
        preferences = records[0] if records else {}
        flags = {
            'noKnownAllergies': 'record:Allergies',
            'noMedicalHistory': 'record:Antécédents médicaux',
            'noFamilyHistory': 'record:Antécédents familiaux',
            'noSurgicalHistory': 'record:Chirurgies / hospitalisations',
            'noOtherDiseases': 'record:Autres maladies',
        }
        for flag in [*flags, 'noKnownDiseases', 'noCurrentTreatments']:
            if flag in preferences and not isinstance(preferences[flag], bool):
                raise serializers.ValidationError({'collections': 'Déclaration d’absence invalide.'})
        diseases = attrs.get('diseases', list(PatientDisease.objects.filter(patient=patient, active=True).values_list('disease__code', flat=True)))
        if 'diseases' in attrs and not diseases and preferences.get('noKnownDiseases') is not True:
            raise serializers.ValidationError({'diseases': 'Confirmez explicitement l’absence des maladies proposées.'})
        if diseases and preferences.get('noKnownDiseases') is True:
            raise serializers.ValidationError({'diseases': 'Une maladie et sa déclaration d’absence sont incompatibles.'})
        history = attrs.get('history', list(HealthHistory.objects.filter(patient=patient).values('kind', 'details')))
        for flag, collection in flags.items():
            if preferences.get(flag) is not True:
                continue
            for row in history:
                details = row.get('details', {})
                category = details.get('collection') if isinstance(details, dict) else None
                category = category or {'allergy': 'record:Allergies', 'surgery': 'record:Chirurgies / hospitalisations', 'other': 'record:Autres maladies', 'history': 'record:Antécédents médicaux'}.get(row['kind'])
                if category == collection:
                    raise serializers.ValidationError({'history': 'Une information et sa déclaration d’absence sont incompatibles.'})
        if preferences.get('noCurrentTreatments') is True and collections.get('treatments'):
            raise serializers.ValidationError({'collections': 'Des traitements sont déjà renseignés.'})
        return attrs

    def validate_diseases(self, value):
        if len(value) != len(set(value)) or Disease.objects.filter(code__in=value).count() != len(value):
            raise serializers.ValidationError('Sélection de maladies invalide.')
        return value

    def validate_profile(self, value):
        routes = {'', '/diseases', '/general-info', '/history-allergies', '/treatments-setup',
                  '/tracking-settings', '/documents-onboarding', '/consent', '/ready'}
        if value.get('onboarding_route', '') not in routes:
            raise serializers.ValidationError('Étape du dossier invalide.')
        details = value.get('tracking_details', {})
        if not isinstance(details, dict) or len(str(details)) > 12000:
            raise serializers.ValidationError('Informations de suivi invalides.')
        return value

    def validate_history(self, value):
        ids = [row['id'] for row in value if 'id' in row]
        owned = HealthHistory.objects.filter(patient=self.context['request'].user, pk__in=ids).count()
        if len(ids) != len(set(ids)) or owned != len(ids):
            raise serializers.ValidationError('Antécédent inaccessible ou dupliqué.')
        for row in value:
            details = row.get('details', {})
            if not isinstance(details, dict) or len(str(details)) > 16000:
                raise serializers.ValidationError('Antécédent invalide.')
        return value


class DossierReadSerializer(serializers.Serializer):
    revision = serializers.IntegerField()
    profile = PatientProfileSerializer()
    diseases = serializers.ListField(child=serializers.SlugField())
    history = HealthHistorySerializer(many=True)
    collections = serializers.DictField()


class DossierView(APIView):
    permission_classes = [IsPatient]

    def snapshot(self, user, profile):
        return {
            'revision': profile.dossier_revision,
            'profile': PatientProfileSerializer(profile).data,
            'diseases': list(PatientDisease.objects.filter(patient=user, active=True)
                             .values_list('disease__code', flat=True)),
            'history': HealthHistorySerializer(HealthHistory.objects.filter(patient=user).order_by('pk'), many=True).data,
            'collections': dict(DossierCollection.objects.filter(patient=user).values_list('key', 'records')),
        }

    @extend_schema(responses={200: DossierReadSerializer})
    @transaction.atomic
    def get(self, request):
        user = User.objects.select_for_update().get(pk=request.user.pk)
        from accounts.authentication import require_active
        require_active(user)
        profile, _ = PatientProfile.objects.get_or_create(user=user)
        return Response(self.snapshot(user, profile))

    @extend_schema(request=DossierWriteSerializer, responses={200: DossierReadSerializer})
    @transaction.atomic
    def patch(self, request):
        user = User.objects.select_for_update().get(pk=request.user.pk)
        from accounts.authentication import require_active
        require_active(user)
        profile, _ = PatientProfile.objects.get_or_create(user=user)
        revision = DossierRevisionSerializer(data=request.data)
        revision.is_valid(raise_exception=True)
        if revision.validated_data['revision'] != profile.dossier_revision:
            return Response({'detail': 'Le dossier a changé. Reconnectez-vous pour récupérer sa dernière version.'},
                            status=status.HTTP_409_CONFLICT)
        serializer = DossierWriteSerializer(data=request.data, context={'request': request})
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        profile_changes = values.get('profile', {})
        after_general = {'/history-allergies', '/treatments-setup', '/tracking-settings',
                         '/documents-onboarding', '/consent', '/ready'}
        advancing = (profile.onboarding_route not in after_general
                     and profile_changes.get('onboarding_route') in after_general)
        required_dimensions = {
            field: 'Cette information est obligatoire.'
            for field in ('height_cm', 'weight_kg')
            if (advancing or (getattr(profile, field) is not None and field in profile_changes))
            and profile_changes.get(field, getattr(profile, field)) is None
        }
        if required_dimensions:
            raise serializers.ValidationError({'profile': required_dimensions})
        for key, value in profile_changes.items():
            setattr(profile, key, value)
        if 'diseases' in values:
            selected = Disease.objects.filter(code__in=values['diseases'])
            PatientDisease.objects.filter(patient=user).exclude(disease__in=selected).update(active=False)
            for disease in selected:
                PatientDisease.objects.update_or_create(patient=user, disease=disease, defaults={'active': True})
        if 'history' in values:
            rows = values['history']
            retained_ids = [row['id'] for row in rows if 'id' in row]
            HealthHistory.objects.filter(patient=user).exclude(pk__in=retained_ids).delete()
            for row in rows:
                record_id = row.pop('id', None)
                if record_id is None:
                    HealthHistory.objects.create(patient=user, **row)
                else:
                    HealthHistory.objects.filter(patient=user, pk=record_id).update(**row)
        for key, records in values.get('collections', {}).items():
            DossierCollection.objects.update_or_create(patient=user, key=key, defaults={'records': records})
        profile.dossier_revision += 1
        profile.save()
        return Response(self.snapshot(user, profile))

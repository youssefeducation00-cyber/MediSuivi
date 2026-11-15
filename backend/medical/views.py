from django.http import FileResponse
from django.db import transaction, IntegrityError
from pathlib import Path
from django.utils.dateparse import parse_datetime
from rest_framework import generics, viewsets, mixins
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError, NotFound
from rest_framework.generics import get_object_or_404
from drf_spectacular.utils import extend_schema, OpenApiTypes
from accounts.permissions import IsPatient
from accounts.models import User
from .models import PatientProfile, Disease, PatientDisease, Indicator, Measurement, HealthHistory, Treatment, Reminder, Document
from .serializers import (PatientProfileSerializer, DiseaseSerializer, PatientDiseaseSerializer, IndicatorSerializer,
                         MeasurementSerializer, HealthHistorySerializer, TreatmentSerializer, ReminderSerializer, DocumentSerializer)


class ProfileView(generics.RetrieveUpdateAPIView):
    permission_classes = [IsPatient]
    serializer_class = PatientProfileSerializer

    def get_object(self):
        return PatientProfile.objects.get_or_create(user=self.request.user)[0]

    @transaction.atomic
    def update(self, request, *args, **kwargs):
        User.objects.select_for_update().get(pk=request.user.pk)
        return super().update(request, *args, **kwargs)

    def perform_update(self, serializer):
        serializer.save(dossier_revision=serializer.instance.dossier_revision + 1)


class OwnedViewSet(viewsets.ModelViewSet):
    permission_classes = [IsPatient]

    def get_queryset(self):
        if getattr(self, 'swagger_fake_view', False):
            return self.queryset.none()
        return self.queryset.filter(patient=self.request.user).order_by('pk')

    def perform_create(self, serializer):
        serializer.save(patient=self.request.user)


class DossierOwnedViewSet(OwnedViewSet):
    """Keep legacy individual endpoints consistent with aggregate revisions."""

    @transaction.atomic
    def mutate_dossier(self, operation, request, *args, **kwargs):
        User.objects.select_for_update().get(pk=request.user.pk)
        profile, _ = PatientProfile.objects.get_or_create(user=request.user)
        response = operation(request, *args, **kwargs)
        profile.dossier_revision += 1
        profile.save(update_fields=['dossier_revision'])
        return response

    def create(self, request, *args, **kwargs):
        return self.mutate_dossier(super().create, request, *args, **kwargs)

    def update(self, request, *args, **kwargs):
        return self.mutate_dossier(super().update, request, *args, **kwargs)

    def destroy(self, request, *args, **kwargs):
        return self.mutate_dossier(super().destroy, request, *args, **kwargs)


class DiseaseViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Disease.objects.order_by('code')
    serializer_class = DiseaseSerializer


class IndicatorViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Indicator.objects.order_by('code')
    serializer_class = IndicatorSerializer

    def get_queryset(self):
        queryset = super().get_queryset()
        disease = self.request.query_params.get('disease')
        return queryset.filter(disease__code=disease) if disease else queryset


class PatientDiseaseViewSet(DossierOwnedViewSet):
    queryset = PatientDisease.objects.all()
    serializer_class = PatientDiseaseSerializer

    def perform_create(self, serializer):
        try:
            with transaction.atomic():
                super().perform_create(serializer)
        except IntegrityError:
            raise ValidationError('Maladie déjà associée.')

    def perform_update(self, serializer):
        try:
            with transaction.atomic():
                serializer.save()
        except IntegrityError:
            raise ValidationError('Maladie déjà associée.')


class MeasurementViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    permission_classes = [IsPatient]
    serializer_class = MeasurementSerializer
    queryset = Measurement.objects.all()

    def get_queryset(self):
        if getattr(self, 'swagger_fake_view', False):
            return self.queryset.none()
        queryset = self.queryset.filter(patient=self.request.user).prefetch_related('values__indicator')
        disease = self.request.query_params.get('disease')
        if disease:
            queryset = queryset.filter(disease__code=disease)
        for parameter, lookup in [('from', 'measured_at__gte'), ('to', 'measured_at__lte')]:
            value = self.request.query_params.get(parameter)
            if value:
                try:
                    parsed = parse_datetime(value)
                except ValueError:
                    parsed = None
                if parsed is None or parsed.tzinfo is None:
                    raise ValidationError({parameter: 'Date ISO 8601 avec fuseau requise.'})
                queryset = queryset.filter(**{lookup: parsed})
        context = self.request.query_params.get('context')
        if context:
            queryset = queryset.filter(context=context)
        return queryset

    def perform_create(self, serializer):
        serializer.save(patient=self.request.user)


class HealthHistoryViewSet(DossierOwnedViewSet):
    queryset = HealthHistory.objects.all()
    serializer_class = HealthHistorySerializer


class TreatmentViewSet(OwnedViewSet):
    queryset = Treatment.objects.all()
    serializer_class = TreatmentSerializer


class ReminderViewSet(OwnedViewSet):
    queryset = Reminder.objects.all()
    serializer_class = ReminderSerializer


class DocumentViewSet(OwnedViewSet):
    queryset = Document.objects.all()
    serializer_class = DocumentSerializer
    http_method_names = ['get', 'post', 'delete', 'head', 'options']

    @transaction.atomic
    def perform_destroy(self, instance):
        instance = get_object_or_404(self.get_queryset().select_for_update(), pk=instance.pk)
        if instance.question_set.exists():
            raise ValidationError('Document joint à une demande : conservation requise.')
        storage, name = instance.file.storage, instance.file.name
        instance.delete()
        transaction.on_commit(lambda: storage.delete(name))

    @extend_schema(responses={(200, 'application/octet-stream'): OpenApiTypes.BINARY})
    @action(detail=True, methods=['get'])
    def download(self, request, pk=None):
        document = self.get_object()
        try:
            stream = document.file.open('rb')
        except FileNotFoundError:
            raise NotFound('Fichier indisponible.') from None
        return FileResponse(stream, as_attachment=True, filename=f'{document.pk}{Path(document.file.name).suffix}')

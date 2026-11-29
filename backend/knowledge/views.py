from django.db import transaction
from django.db.models import Q, F
from rest_framework.generics import get_object_or_404
from django.utils import timezone
from rest_framework import viewsets, mixins
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.exceptions import ValidationError
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from accounts.permissions import IsModerator, IsSpecialist
from .models import FAQEntry
from .serializers import PublicFAQSerializer, PrepareFAQSerializer, PublishFAQSerializer, ReviseFAQSerializer, check_anonymized
import unicodedata


reference_language = OpenApiParameter(
    'language', str, enum=['en', 'fr', 'ar'], default='en',
    description='Return references available in the requested language.',
)


@extend_schema_view(
    list=extend_schema(parameters=[reference_language]),
    retrieve=extend_schema(parameters=[reference_language]),
)
class ImportedFAQViewSet(viewsets.ReadOnlyModelViewSet):
    """Read-only access to MedQuAD references and available translations."""
    from .serializers import ImportedFAQSerializer
    serializer_class = ImportedFAQSerializer

    def requested_language(self):
        language = self.request.query_params.get('language', 'en')
        if language not in ('en', 'fr', 'ar'):
            raise ValidationError('Langue disponible : en, fr, ar.')
        return language

    def get_serializer_context(self):
        return {**super().get_serializer_context(), 'language': self.requested_language()}

    def get_permissions(self):
        from rest_framework.permissions import BasePermission

        class ReferenceReader(BasePermission):
            def has_permission(self, request, view):
                u = request.user
                return u.is_authenticated and (u.role in ['patient', 'moderator'] or
                    (u.role == 'specialist' and u.professional_verified))
        return [ReferenceReader()]

    def get_queryset(self):
        from .models import ImportedFAQ
        qs = ImportedFAQ.objects.select_related('disease').all()
        language = self.requested_language()
        if language != 'en':
            qs = qs.filter(translations__has_key=language)
        disease = self.request.query_params.get('disease', '')
        if disease:
            qs = qs.filter(disease__code=disease)
        search = self.request.query_params.get('search', '').strip()
        if len(search) > 200:
            raise ValidationError('Recherche limitée à 200 caractères.')
        for word in search.split():
            if language == 'en':
                qs = qs.filter(Q(question__icontains=word) | Q(answer__icontains=word) | Q(focus__icontains=word))
            else:
                qs = qs.filter(
                    Q(**{f'translations__{language}__question__icontains': word}) |
                    Q(**{f'translations__{language}__answer__icontains': word}) |
                    Q(**{f'translations__{language}__focus__icontains': word})
                )
        return qs


def normalized(text):
    text = ''.join(char for char in unicodedata.normalize('NFKD', text.lower()) if not unicodedata.combining(char))
    return text.translate(str.maketrans({'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', 'ى': 'ي', 'ـ': '', 'œ': 'oe', 'æ': 'ae'}))


class FAQViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = PublicFAQSerializer
    queryset = FAQEntry.objects.all()
    search_fields = ['question', 'answer']

    def filter_queryset(self, queryset):
        if self.action != 'list':
            return queryset
        query = self.request.query_params.get('search', '').strip()
        if len(query) > 200:
            raise ValidationError('Recherche limitée à 200 caractères.')
        words = normalized(query).split()
        if not words:
            return queryset
        ranked = []
        for entry in queryset:
            content = normalized(' '.join([entry.question, entry.answer, *entry.synonyms]))
            score = sum(word in content for word in words)
            if score:
                ranked.append((score, entry))
        return [entry for _, entry in sorted(ranked, key=lambda row: (-row[0], -row[1].pk))]

    def get_queryset(self):
        qs = self.queryset.filter(published_at__isnull=False).filter(Q(review_on__isnull=True) | Q(review_on__gt=timezone.localdate()))
        for key in ['language', 'disease__code']:
            value = self.request.query_params.get('disease' if key == 'disease__code' else key)
            if value:
                qs = qs.filter(**{key: value})
        return qs


class FAQProposalViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    queryset = FAQEntry.objects.all()
    serializer_class = PrepareFAQSerializer

    def get_queryset(self):
        if getattr(self, 'swagger_fake_view', False):
            return self.queryset.none()
        if self.action == 'revise':
            return self.queryset.all()
        if self.request.user.role == 'specialist':
            return self.queryset.filter(published_at__isnull=True, source__specialist=self.request.user, source__question__consent=True,
                source__question__specialist=self.request.user, source__revision=F('source__question__revision'))
        return self.queryset.filter(published_at__isnull=True)

    def get_permissions(self):
        if self.action in ['create', 'revise']:
            return [IsModerator()]
        if self.action == 'publish':
            return [IsSpecialist()]
        from rest_framework.permissions import BasePermission

        class Professional(BasePermission):
            def has_permission(self, request, view):
                return request.user.is_authenticated and request.user.role in ['moderator', 'specialist']
        return [Professional()]

    def get_serializer_class(self):
        if self.action == 'revise':
            return ReviseFAQSerializer
        return PublishFAQSerializer if self.action == 'publish' else PrepareFAQSerializer

    @extend_schema(responses=PrepareFAQSerializer)
    @action(detail=True, methods=['post'])
    @transaction.atomic
    def revise(self, request, pk=None):
        from questions.models import Question
        proposal = get_object_or_404(self.get_queryset().select_for_update(of=('self',)), pk=pk)
        q = Question.objects.select_for_update().get(pk=proposal.source.question_id)
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        if values['revision'] != proposal.revision:
            raise ValidationError('La FAQ a changé. Actualisez avant de la modifier.')
        check_anonymized(values['question'], values['answer'] + ' ' + ' '.join(values['synonyms']), values['anonymized'])
        source = proposal.source
        if (not source.validated_at or not q.consent or source.revision != q.revision or
                source.specialist_id != q.specialist_id):
            raise ValidationError('La réponse source doit être encore validée et autorisée.')
        if proposal.review_on and proposal.review_on <= timezone.localdate():
            raise ValidationError('Date de revue expirée. Une nouvelle préparation est nécessaire.')
        for field in ['question', 'answer', 'language', 'synonyms', 'anonymized']:
            setattr(proposal, field, values[field])
        proposal.revision += 1
        proposal.prepared_by = request.user
        proposal.published_at = None
        proposal.published_by = None
        proposal.save()
        return Response(PrepareFAQSerializer(proposal).data)

    def perform_create(self, serializer):
        # Lock source question so revocation/revision cannot race preparation.
        from questions.models import Question
        with transaction.atomic():
            source = serializer.validated_data['source']
            q = Question.objects.select_for_update().get(pk=source.question_id)
            if not q.consent or q.revision != source.revision:
                raise ValidationError('Source révoquée ou modifiée.')
            serializer.save(prepared_by=self.request.user)

    @extend_schema(responses=PublicFAQSerializer)
    @action(detail=True, methods=['post'])
    @transaction.atomic
    def publish(self, request, pk=None):
        from questions.models import Question
        proposal = get_object_or_404(self.get_queryset().select_for_update(of=('self',)), pk=pk)
        source = proposal.source
        q = Question.objects.select_for_update().get(pk=source.question_id)
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        attrs = serializer.validated_data
        check_anonymized(attrs['question'], attrs['answer'] + ' ' + ' '.join(attrs['synonyms']), attrs['anonymized'])
        if (proposal.published_at or attrs['revision'] != proposal.revision or attrs['question'] != proposal.question or
            attrs['answer'] != proposal.answer or attrs['language'] != proposal.language or attrs['synonyms'] != proposal.synonyms or not q.consent or
            not source.validated_at or q.revision != source.revision or source.specialist_id != request.user.pk or
            q.specialist_id != request.user.pk):
            raise ValidationError('Version exacte et validation du spécialiste source requises.')
        if proposal.review_on and proposal.review_on <= timezone.localdate():
            raise ValidationError('Date de revue expirée.')
        proposal.published_at = timezone.now()
        proposal.published_by = request.user
        proposal.save(update_fields=['published_at', 'published_by'])
        return Response(PublicFAQSerializer(proposal).data)

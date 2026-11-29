import re
from django.utils import timezone
from rest_framework import serializers
from .models import FAQEntry, ImportedFAQ


class ImportedFAQSerializer(serializers.ModelSerializer):
    disease_code = serializers.CharField(source='disease.code', read_only=True)

    def to_representation(self, instance):
        data = super().to_representation(instance)
        language = self.context.get('language', 'en')
        if language in instance.translations:
            translation = instance.translations[language]
            for field in ('focus', 'question', 'answer'):
                data[field] = translation[field]
            data['language'] = language
            data['attribution'] += (' Traduction automatique en français.' if language == 'fr'
                                    else ' ترجمة آلية إلى العربية.')
        return data

    class Meta:
        model = ImportedFAQ
        fields = ['id', 'disease', 'disease_code', 'focus', 'question', 'answer',
                  'language', 'source_name', 'source_url', 'dataset_url', 'dataset_revision',
                  'source_file', 'license', 'attribution', 'review_status', 'imported_at']


def check_anonymized(question, answer, attested):
    if not attested or re.search(r'\S+@\S+|\+?\d[\d\s.-]{7,}\d|Q-\d+', f'{question} {answer}'):
        raise serializers.ValidationError('Anonymisation à vérifier : identifiants détectés ou attestation absente.')


class PublicFAQSerializer(serializers.ModelSerializer):
    class Meta:
        model = FAQEntry
        fields = ['id', 'disease', 'question', 'answer', 'language', 'synonyms', 'published_at', 'review_on', 'revision']


class PrepareFAQSerializer(serializers.ModelSerializer):
    synonyms = serializers.ListField(child=serializers.CharField(max_length=80), max_length=20, required=False, default=list)
    class Meta:
        model = FAQEntry
        fields = ['id', 'source', 'disease', 'question', 'answer', 'language', 'synonyms', 'anonymized', 'revision', 'review_on']
        read_only_fields = ['id', 'revision']

    def validate(self, attrs):
        check_anonymized(attrs['question'], attrs['answer'] + ' ' + ' '.join(attrs.get('synonyms', [])), attrs.get('anonymized', False))
        source = attrs['source']
        q = source.question
        if (not source.validated_at or source.revision != q.revision or not q.consent or
            source.specialist_id != q.specialist_id or attrs['disease'].pk != q.disease_id):
            raise serializers.ValidationError('Réponse source validée et actuelle requise.')
        if attrs.get('review_on') and attrs['review_on'] <= timezone.localdate():
            raise serializers.ValidationError('Date de revue future requise.')
        return attrs


class PublishFAQSerializer(serializers.Serializer):
    revision = serializers.IntegerField(min_value=1)
    question = serializers.CharField(max_length=4000, trim_whitespace=False)
    answer = serializers.CharField(max_length=12000, trim_whitespace=False)
    language = serializers.ChoiceField(choices=['fr', 'ar'])
    anonymized = serializers.BooleanField()
    synonyms = serializers.ListField(child=serializers.CharField(max_length=80), max_length=20, required=False, default=list)


class ReviseFAQSerializer(PublishFAQSerializer):
    pass

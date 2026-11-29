from django.conf import settings
from django.db import models


class ImportedFAQ(models.Model):
    """Reference corpus, deliberately separate from clinically published FAQEntry."""
    external_id = models.CharField(max_length=200, unique=True)
    disease = models.ForeignKey('medical.Disease', on_delete=models.PROTECT)
    focus = models.CharField(max_length=500)
    question = models.TextField()
    answer = models.TextField()
    translations = models.JSONField(default=dict, blank=True)
    question_type = models.CharField(max_length=100, blank=True)
    language = models.CharField(max_length=2, default='en', editable=False)
    source_name = models.CharField(max_length=100)
    source_url = models.URLField(max_length=1000)
    dataset_url = models.URLField(default='https://github.com/abachaa/MedQuAD', editable=False)
    dataset_revision = models.CharField(max_length=40)
    source_file = models.CharField(max_length=500)
    license = models.CharField(max_length=80, default='CC BY 4.0', editable=False)
    attribution = models.TextField()
    content_sha256 = models.CharField(max_length=64)
    review_status = models.CharField(max_length=30, default='needs_review', editable=False)
    imported_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['disease_id', 'external_id']


class FAQEntry(models.Model):
    source = models.ForeignKey('questions.Answer', on_delete=models.PROTECT, related_name='faq_entries')
    disease = models.ForeignKey('medical.Disease', on_delete=models.PROTECT)
    question = models.TextField(max_length=4000)
    answer = models.TextField(max_length=12000)
    language = models.CharField(max_length=2, choices=[('fr', 'Français'), ('ar', 'Arabe')])
    synonyms = models.JSONField(default=list, blank=True)
    anonymized = models.BooleanField(default=False)
    revision = models.PositiveIntegerField(default=1)
    prepared_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='+')
    published_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='+', null=True)
    published_at = models.DateTimeField(null=True)
    review_on = models.DateField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']

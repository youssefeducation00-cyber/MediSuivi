from django.conf import settings
from django.db import models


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

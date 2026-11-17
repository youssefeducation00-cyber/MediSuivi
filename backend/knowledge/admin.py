from django.contrib import admin
from .models import ImportedFAQ


@admin.register(ImportedFAQ)
class ImportedFAQAdmin(admin.ModelAdmin):
    list_display = ['question', 'disease', 'source_name', 'review_status', 'imported_at']
    list_filter = ['disease', 'source_name', 'review_status']
    search_fields = ['question', 'answer', 'focus']
    readonly_fields = [field.name for field in ImportedFAQ._meta.fields]

    def has_add_permission(self, request):
        return False

    def has_delete_permission(self, request, obj=None):
        return False

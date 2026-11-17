from django.contrib import admin
from django.contrib.auth.admin import UserAdmin
from .models import User


@admin.register(User)
class MediSuiviUserAdmin(UserAdmin):
    readonly_fields = ['deleted_at', 'purge_after', 'purged_at', 'privacy_notice_version', 'privacy_notice_accepted_at']
    list_filter = ['role', 'is_active', 'email_verified', 'deleted_at']
    ordering = ['email']
    list_display = ['email', 'role', 'is_active', 'email_verified', 'professional_verified']
    search_fields = ['email', 'first_name', 'last_name']
    fieldsets = (
        (None, {'fields': ('email', 'password')}),
        ('Profil', {'fields': ('first_name', 'last_name', 'phone', 'language')}),
        ('MediSuivi', {'fields': ('role', 'email_verified', 'professional_verified', 'specialty', 'professional_number', 'available')}),
        ('Droits', {'fields': ('is_active', 'is_staff', 'is_superuser', 'groups', 'user_permissions')}),
        ('Confidentialité et conservation', {'fields': ('privacy_notice_version', 'privacy_notice_accepted_at', 'deleted_at', 'purge_after', 'purged_at')}),
        ('Dates', {'fields': ('last_login', 'date_joined')}),
    )
    add_fieldsets = ((None, {'fields': ('email', 'password1', 'password2', 'role')}),)

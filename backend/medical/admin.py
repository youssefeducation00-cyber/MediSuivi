from django.contrib import admin
from .models import Disease, Indicator
admin.site.register([Disease, Indicator])

from django.contrib import admin
from django.urls import path, include
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView
from .health import live, ready

urlpatterns = [
    path('health/live/', live, name='health-live'),
    path('health/ready/', ready, name='health-ready'),
    path('admin/', admin.site.urls),
    path('api/v1/auth/', include('accounts.urls')),
    path('api/v1/', include('medical.urls')),
    path('api/v1/', include('questions.urls')),
    path('api/v1/', include('knowledge.urls')),
    path('api/schema/', SpectacularAPIView.as_view(), name='schema'),
    path('api/docs/', SpectacularSwaggerView.as_view(url_name='schema'), name='swagger-ui'),
]

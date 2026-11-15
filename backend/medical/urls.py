from django.urls import path, include
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
for prefix, view, basename in [
    ('diseases', views.DiseaseViewSet, 'disease'), ('indicators', views.IndicatorViewSet, 'indicator'),
    ('patient-diseases', views.PatientDiseaseViewSet, 'patient-disease'), ('measurements', views.MeasurementViewSet, 'measurement'),
    ('health-history', views.HealthHistoryViewSet, 'health-history'), ('treatments', views.TreatmentViewSet, 'treatment'),
    ('reminders', views.ReminderViewSet, 'reminder'), ('documents', views.DocumentViewSet, 'document'),
]:
    router.register(prefix, view, basename=basename)
from .dossier import DossierView

urlpatterns = [path('dossier/', DossierView.as_view()), path('profile/', views.ProfileView.as_view()), path('', include(router.urls))]

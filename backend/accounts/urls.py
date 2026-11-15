from django.urls import path
from . import views

urlpatterns = [
    path('register/', views.RegisterView.as_view()),
    path('professional-register/', views.ProfessionalRegisterView.as_view()),
    path('verify/', views.VerifyView.as_view()),
    path('resend-code/', views.RequestCodeView.as_view()),
    path('login/', views.LoginView.as_view()),
    path('mfa/verify/', views.MFAVerifyView.as_view()),
    path('refresh/', views.RefreshView.as_view()),
    path('logout/', views.LogoutView.as_view()),
    path('password-reset/', views.RequestResetView.as_view()),
    path('password-reset/confirm/', views.ResetView.as_view()),
    path('me/', views.MeView.as_view()),
    path('specialists/', views.SpecialistListView.as_view()),
]

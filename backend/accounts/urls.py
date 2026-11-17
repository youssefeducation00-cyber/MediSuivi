from django.urls import path
from . import views, privacy_views

urlpatterns = [
    path('revoke-sharing/', privacy_views.RevokeSharingView.as_view()),
    path('privacy/', privacy_views.PrivacyView.as_view()),
    path('data-export/', privacy_views.DataExportView.as_view()),
    path('delete-account/', privacy_views.DeleteAccountView.as_view()),
    path('change-password/', privacy_views.ChangePasswordView.as_view()),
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

from rest_framework.routers import DefaultRouter
from .views import FAQViewSet, FAQProposalViewSet, ImportedFAQViewSet
router = DefaultRouter()
router.register('faq', FAQViewSet, basename='faq')
router.register('faq-proposals', FAQProposalViewSet, basename='faq-proposal')
router.register('reference-library', ImportedFAQViewSet, basename='reference-library')
urlpatterns = router.urls

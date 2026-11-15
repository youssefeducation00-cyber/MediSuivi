from rest_framework.routers import DefaultRouter
from .views import FAQViewSet, FAQProposalViewSet
router = DefaultRouter()
router.register('faq', FAQViewSet, basename='faq')
router.register('faq-proposals', FAQProposalViewSet, basename='faq-proposal')
urlpatterns = router.urls

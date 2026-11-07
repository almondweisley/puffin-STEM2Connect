from rest_framework.routers import SimpleRouter

from .views import CourseViewSet, DocumentViewSet

router = SimpleRouter()
router.register("courses", CourseViewSet, basename="course")
router.register("documents", DocumentViewSet, basename="document")

urlpatterns = router.urls
from django.urls import path

from .views import AskView

urlpatterns = [
    path("courses/<int:pk>/ask/", AskView.as_view(), name="course-ask"),
]
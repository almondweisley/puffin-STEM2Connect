from django.urls import path

from .views import CoursePlanView

urlpatterns = [
    path("courses/<int:pk>/plan/", CoursePlanView.as_view(), name="course-plan"),
]
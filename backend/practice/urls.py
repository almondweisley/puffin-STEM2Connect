from django.urls import path

from .views import AnswerQuestionView, GenerateQuestionsView, WeakTopicsView

urlpatterns = [
    path(
        "courses/<int:pk>/practice/generate/",
        GenerateQuestionsView.as_view(),
        name="practice-generate",
    ),
    path(
        "courses/<int:pk>/practice/weak-topics/",
        WeakTopicsView.as_view(),
        name="practice-weak-topics",
    ),
    path(
        "practice/questions/<int:pk>/answer/",
        AnswerQuestionView.as_view(),
        name="practice-answer",
    ),
]
from django.shortcuts import get_object_or_404
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from ai.gemini_client import AIBlockedError, AIUnavailableError
from courses.models import Course

from .models import Question
from .serializers import (
    AnswerSerializer,
    AttemptSerializer,
    GenerateSerializer,
    QuestionSerializer,
)
from .services.answer_marker import AlreadyAnsweredError, MarkingReplyError, mark_answer
from .services.question_generator import (
    NoNotesForTopicError,
    QuestionReplyError,
    generate_questions,
)
from .services.weak_topics import MIN_ANSWERS, WEAK_BELOW_PERCENT, topic_progress
from .throttles import PracticeBurstThrottle, PracticeDailyThrottle

# The request is valid, but the AI refuses it. 422 (not 400) so the app can tell
# "reword it" apart from "fix your request", as in the tutor.
HTTP_422_BLOCKED = 422


class GenerateQuestionsView(APIView):
    """POST /api/courses/<id>/practice/generate/ : write practice questions for a topic."""

    throttle_classes = [PracticeBurstThrottle, PracticeDailyThrottle]

    def post(self, request, pk):
        course = get_object_or_404(Course, pk=pk, owner=request.user)
        serializer = GenerateSerializer(data=request.data, context={"course": course})
        serializer.is_valid(raise_exception=True)
        try:
            questions = generate_questions(
                serializer.validated_data["topic"],
                serializer.validated_data["count"],
            )
        except NoNotesForTopicError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        except AIBlockedError as exc:  # must come before AIUnavailableError (its parent)
            return Response({"detail": str(exc)}, status=HTTP_422_BLOCKED)
        except (QuestionReplyError, AIUnavailableError) as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response(
            {"questions": QuestionSerializer(questions, many=True).data},
            status=status.HTTP_201_CREATED,
        )


class AnswerQuestionView(APIView):
    """POST /api/practice/questions/<id>/answer/ : mark the student's answer."""

    throttle_classes = [PracticeBurstThrottle, PracticeDailyThrottle]

    def post(self, request, pk):
        # The question must belong to one of the student's own courses.
        question = get_object_or_404(
            Question.objects.select_related("topic__course"),
            pk=pk,
            topic__course__owner=request.user,
        )
        serializer = AnswerSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            attempt = mark_answer(question, serializer.validated_data["answer"])
        except AlreadyAnsweredError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_409_CONFLICT)
        except AIBlockedError as exc:  # must come before AIUnavailableError (its parent)
            return Response({"detail": str(exc)}, status=HTTP_422_BLOCKED)
        except (MarkingReplyError, AIUnavailableError) as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response(AttemptSerializer(attempt).data, status=status.HTTP_201_CREATED)


class WeakTopicsView(APIView):
    """GET /api/courses/<id>/practice/weak-topics/ : how the student is doing per topic.

    No AI is involved, so there is no throttle: it is a quick database query.
    """

    def get(self, request, pk):
        course = get_object_or_404(Course, pk=pk, owner=request.user)
        return Response(
            {
                "min_answers": MIN_ANSWERS,
                "weak_below_percent": WEAK_BELOW_PERCENT,
                "topics": topic_progress(course),
            }
        )
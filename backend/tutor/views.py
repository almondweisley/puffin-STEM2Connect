from django.shortcuts import get_object_or_404
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from ai.gemini_client import AIBlockedError, AIUnavailableError
from courses.models import Course

from .serializers import AskSerializer
from .services.answerer import AnswerError, NoNotesError, answer_question
from .throttles import AskBurstThrottle, AskDailyThrottle

# The request is valid, but the AI refuses to answer it. 422 is used (not 400) so the
# app can tell "reword your question" apart from "fix your request" (400).
HTTP_422_BLOCKED = 422


class AskView(APIView):
    """POST /api/courses/<id>/ask/ : ask the tutor a question about one course."""

    throttle_classes = [AskBurstThrottle, AskDailyThrottle]

    def post(self, request, pk):
        course = get_object_or_404(Course, pk=pk, owner=request.user)
        serializer = AskSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            result = answer_question(
                course,
                serializer.validated_data["question"],
                serializer.validated_data["mode"],
            )
        except NoNotesError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        except AIBlockedError as exc:  # must come before AIUnavailableError (its parent)
            return Response({"detail": str(exc)}, status=HTTP_422_BLOCKED)
        except (AnswerError, AIUnavailableError) as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response(result)
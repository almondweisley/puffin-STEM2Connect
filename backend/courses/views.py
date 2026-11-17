from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response

from ai.gemini_client import AIUnavailableError

from .models import Document
from .serializers import CourseSerializer, DocumentSerializer, TopicSerializer
from .services import topic_extractor
from .services.document_processor import process_document


class CourseViewSet(viewsets.ModelViewSet):
    serializer_class = CourseSerializer
    http_method_names = ["get", "post", "patch", "delete", "head", "options"]

    def get_queryset(self):
        return self.request.user.courses.all()

    def perform_create(self, serializer):
        serializer.save(owner=self.request.user)

    @action(detail=True, methods=["get"])
    def topics(self, request, pk=None):
        course = self.get_object()
        return Response(TopicSerializer(course.topics.all(), many=True).data)

    @action(detail=True, methods=["post"], url_path="extract-topics")
    def extract_topics(self, request, pk=None):
        course = self.get_object()
        try:
            topics = topic_extractor.extract_topics(course)
        except topic_extractor.TopicExtractionError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        except AIUnavailableError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        return Response(TopicSerializer(topics, many=True).data)


class DocumentViewSet(
    mixins.CreateModelMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.DestroyModelMixin,
    viewsets.GenericViewSet,
):
    serializer_class = DocumentSerializer
    parser_classes = [MultiPartParser]

    def get_queryset(self):
        documents = Document.objects.filter(course__owner=self.request.user)
        course_id = self.request.query_params.get("course")
        if course_id is not None:
            if not course_id.isdigit():
                return documents.none()
            documents = documents.filter(course_id=course_id)
        return documents

    def perform_create(self, serializer):
        upload = serializer.validated_data["file"]
        document = serializer.save()
        upload.seek(0)
        process_document(document, upload.read())
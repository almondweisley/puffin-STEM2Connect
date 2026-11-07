
from rest_framework import mixins, viewsets
from rest_framework.parsers import MultiPartParser

from .models import Document
from .serializers import CourseSerializer, DocumentSerializer
from .services.document_processor import process_document


class CourseViewSet(viewsets.ModelViewSet):
    serializer_class = CourseSerializer
    http_method_names = ["get", "post", "patch", "delete", "head", "options"]

    def get_queryset(self):
        return self.request.user.courses.all()

    def perform_create(self, serializer):
        serializer.save(owner=self.request.user)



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
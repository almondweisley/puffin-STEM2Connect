from django.utils import timezone
from rest_framework import serializers

from .models import Course, Document, Topic
from .services.file_types import detect_file_type

MAX_PDF_BYTES = 20 * 1024 * 1024
MAX_IMAGE_BYTES = 10 * 1024 * 1024


class CourseSerializer(serializers.ModelSerializer):
    class Meta:
        model = Course
        fields = ["id", "name", "code", "exam_date", "created_at", "updated_at"]
        read_only_fields = ["id", "created_at", "updated_at"]

    def validate_code(self, value):
        return value.strip().upper()

    def validate_exam_date(self, value):
        if value is not None and value < timezone.localdate():
            raise serializers.ValidationError("The exam date can't be in the past.")
        return value


class DocumentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Document
        fields = [
            "id", "course", "file", "original_name", "kind", "file_type",
            "page_count", "ocr_used", "status", "error_message", "uploaded_at",
        ]
        read_only_fields = [
            "original_name", "file_type", "page_count", "ocr_used",
            "status", "error_message", "uploaded_at",
        ]
        extra_kwargs = {"file": {"write_only": True}}

    def get_fields(self):
        fields = super().get_fields()
        request = self.context.get("request")
        if request and request.user.is_authenticated:
            fields["course"].queryset = Course.objects.filter(owner=request.user)
        return fields

    def validate(self, attrs):
        upload = attrs["file"]
        header = upload.read(1024)
        upload.seek(0)

        file_type, _ = detect_file_type(header)
        if file_type is None:
            raise serializers.ValidationError({"file": "Upload a PDF, JPG or PNG file."})

        limit = MAX_PDF_BYTES if file_type == "pdf" else MAX_IMAGE_BYTES
        if upload.size > limit:
            raise serializers.ValidationError(
                {"file": f"This file is too large. The limit is {limit // (1024 * 1024)} MB."}
            )

        attrs["file_type"] = file_type
        attrs["original_name"] = upload.name[:255]
        return attrs


class TopicSerializer(serializers.ModelSerializer):
    class Meta:
        model = Topic
        fields = ["id", "order", "title", "description"]
        read_only_fields = fields
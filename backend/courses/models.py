from django.conf import settings
from django.db import models
import uuid
from pathlib import Path
from pgvector.django import VectorField


class Course(models.Model):
    owner = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="courses",
    )
    name = models.CharField(max_length=200)
    code = models.CharField(max_length=20, blank=True)
    exam_date = models.DateField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.code} {self.name}".strip()


def document_upload_path(instance, filename):
    extension = Path(filename).suffix.lower()
    return f"documents/user_{instance.course.owner_id}/{uuid.uuid4().hex}{extension}"


class Document(models.Model):
    class Kind(models.TextChoices):
        OUTLINE = "outline", "Course outline"
        NOTES = "notes", "Lecture notes"
        PAST_PAPER = "past_paper", "Past paper"

    class FileType(models.TextChoices):
        PDF = "pdf", "PDF"
        IMAGE = "image", "Image"

    class Status(models.TextChoices):
        PROCESSING = "processing", "Processing"
        READY = "ready", "Ready"
        FAILED = "failed", "Failed"

    course = models.ForeignKey(
        Course,
        on_delete=models.CASCADE,
        related_name="documents",
    )
    file = models.FileField(upload_to=document_upload_path)
    original_name = models.CharField(max_length=255)
    kind = models.CharField(max_length=20, choices=Kind.choices)
    file_type = models.CharField(max_length=10, choices=FileType.choices)
    page_count = models.PositiveIntegerField(default=0)
    ocr_used = models.BooleanField(default=False)
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.PROCESSING,
    )
    error_message = models.TextField(blank=True)
    uploaded_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-uploaded_at"]

    def __str__(self):
        return self.original_name




class Topic(models.Model):
    course = models.ForeignKey(
        Course,
        on_delete=models.CASCADE,
        related_name="topics",
    )
    title = models.CharField(max_length=255)
    description = models.TextField(blank=True)
    order = models.PositiveIntegerField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["order"]
        constraints = [
            models.UniqueConstraint(
                fields=["course", "order"],
                name="unique_topic_order_per_course",
            ),
        ]

    def __str__(self):
        return f"{self.order}. {self.title}" 



class Chunk(models.Model):
    document = models.ForeignKey(
        Document,
        on_delete=models.CASCADE,
        related_name="chunks",
    )
    course = models.ForeignKey(
        Course,
        on_delete=models.CASCADE,
        related_name="chunks",
    )
    page_number = models.PositiveIntegerField()
    chunk_index = models.PositiveIntegerField()
    text = models.TextField()
    embedding = VectorField(dimensions=settings.EMBEDDING_DIMENSIONS)
    from_ocr = models.BooleanField(default=False)

    class Meta:
        ordering = ["document", "chunk_index"]
        constraints = [
            models.UniqueConstraint(
                fields=["document", "chunk_index"],
                name="unique_chunk_index_per_document",
            ),
        ]

    def __str__(self):
        return f"{self.document} p.{self.page_number} #{self.chunk_index}"
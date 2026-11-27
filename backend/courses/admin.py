from django.contrib import admin

from .models import Chunk, Course, Document, Topic


@admin.register(Course)
class CourseAdmin(admin.ModelAdmin):
    list_display = ("name", "code", "owner", "exam_date")


@admin.register(Document)
class DocumentAdmin(admin.ModelAdmin):
    list_display = ("original_name", "course", "kind", "status", "page_count")
    list_filter = ("kind", "status")


@admin.register(Topic)
class TopicAdmin(admin.ModelAdmin):
    list_display = ("title", "course", "order")


@admin.register(Chunk)
class ChunkAdmin(admin.ModelAdmin):
    list_display = ("document", "page_number", "chunk_index", "from_ocr")
    exclude = ("embedding",)
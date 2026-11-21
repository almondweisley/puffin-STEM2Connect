from rest_framework import serializers

from courses.models import Topic

from .models import Attempt, Question
from .services.answer_marker import MAX_ANSWER_CHARS
from .services.question_generator import DEFAULT_COUNT, MAX_COUNT


class GenerateSerializer(serializers.Serializer):
    topic = serializers.PrimaryKeyRelatedField(queryset=Topic.objects.none())
    count = serializers.IntegerField(
        min_value=1, max_value=MAX_COUNT, default=DEFAULT_COUNT
    )

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        # Only this course's topics are accepted. A topic of another course (or of
        # another student) looks exactly like a topic that doesn't exist.
        self.fields["topic"].queryset = Topic.objects.filter(
            course=self.context["course"]
        )


class QuestionSerializer(serializers.ModelSerializer):
    """What the app sees before answering. marking_guide is deliberately not in this list."""

    class Meta:
        model = Question
        fields = ["id", "topic", "text", "max_marks", "created_at"]
        read_only_fields = fields


class AnswerSerializer(serializers.Serializer):
    answer = serializers.CharField(max_length=MAX_ANSWER_CHARS)


class AttemptSerializer(serializers.ModelSerializer):
    """The result of marking. The guide is revealed here, after the student has answered."""

    max_marks = serializers.IntegerField(source="question.max_marks", read_only=True)
    marking_guide = serializers.CharField(
        source="question.marking_guide", read_only=True
    )

    class Meta:
        model = Attempt
        fields = [
            "id",
            "question",
            "marks_awarded",
            "max_marks",
            "feedback",
            "marking_guide",
            "created_at",
        ]
        read_only_fields = fields
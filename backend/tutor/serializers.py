from rest_framework import serializers

MAX_QUESTION_CHARS = 1000


class AskSerializer(serializers.Serializer):
    question = serializers.CharField(max_length=MAX_QUESTION_CHARS)
    mode = serializers.ChoiceField(choices=["full", "hint"], default="full")
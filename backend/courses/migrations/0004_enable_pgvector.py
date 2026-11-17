from django.db import migrations
from pgvector.django import VectorExtension


class Migration(migrations.Migration):
    dependencies = [
        ("courses", "0003_topic"),
    ]

    operations = [
        VectorExtension(),
    ]
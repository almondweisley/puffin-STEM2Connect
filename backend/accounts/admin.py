from django.contrib import admin
from django.contrib.auth.admin import UserAdmin

from .models import User


@admin.register(User)
class CustomUserAdmin(UserAdmin):
    ordering = ("email",)
    list_display = ("email", "university", "is_staff", "accepted_ai_notice")
    search_fields = ("email", "university")
    fieldsets = (
        (None, {"fields": ("email", "password")}),
        ("Profile", {"fields": ("university", "accepted_ai_notice")}),
        ("Permissions", {"fields": ("is_active", "is_staff", "is_superuser", "groups", "user_permissions")}),
    )
    add_fieldsets = (
        (None, {
            "classes": ("wide",),
            "fields": ("email", "university", "accepted_ai_notice", "password1", "password2"),
        }),
    )
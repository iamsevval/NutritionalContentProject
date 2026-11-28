import os
from django.apps import AppConfig


class ApiConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "api"

    def ready(self):
        if os.environ.get("PRELOAD_OCR", "False").lower() in ("1", "true", "yes"):
            from .services.ocr_service import get_ocr_reader

            get_ocr_reader()

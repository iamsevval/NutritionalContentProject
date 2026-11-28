import sys
from types import SimpleNamespace
from unittest.mock import MagicMock, patch
from django.contrib.auth.models import User
from django.test import SimpleTestCase
from rest_framework.test import APITestCase

from api.services import ocr_service


class AuthAndPermissionTests(APITestCase):
    def setUp(self):
        self.register_url = "/register/"
        self.login_url = "/login/"
        self.logout_url = "/logout/"

    def test_register_returns_token_and_creates_profile(self):
        res = self.client.post(
            self.register_url,
            {"username": "sevval", "password": "secret123", "allergies": "Gluten"},
            format="json",
        )
        self.assertEqual(res.status_code, 201)
        self.assertEqual(res.data["durum"], "basarili")
        self.assertIn("token", res.data)
        self.assertEqual(res.data["username"], "sevval")
        self.assertTrue(User.objects.filter(username="sevval").exists())

    def test_login_returns_token_and_rejects_bad_password(self):
        self.client.post(
            self.register_url,
            {"username": "zeynep", "password": "secret123"},
            format="json",
        )
        bad_res = self.client.post(
            self.login_url,
            {"username": "zeynep", "password": "wrong"},
            format="json",
        )
        self.assertEqual(bad_res.status_code, 401)

        ok_res = self.client.post(
            self.login_url,
            {"username": "zeynep", "password": "secret123"},
            format="json",
        )
        self.assertEqual(ok_res.status_code, 200)
        self.assertIn("token", ok_res.data)
        self.assertEqual(ok_res.data["username"], "zeynep")

    def test_protected_endpoints_require_authentication(self):
        self.assertEqual(self.client.get("/profile/").status_code, 401)
        self.assertEqual(self.client.get("/history/").status_code, 401)
        self.assertEqual(self.client.post("/upload/", {}, format="multipart").status_code, 401)
        self.assertEqual(self.client.post("/barcode/", {"barcode": "123"}, format="json").status_code, 401)

    def test_profile_and_history_block_cross_user_access(self):
        res_a = self.client.post(
            self.register_url,
            {"username": "user_a", "password": "secret123"},
            format="json",
        )
        res_b = self.client.post(
            self.register_url,
            {"username": "user_b", "password": "secret123"},
            format="json",
        )
        token_a = res_a.data["token"]
        user_b_id = res_b.data["user_id"]

        self.client.credentials(HTTP_AUTHORIZATION=f"Token {token_a}")
        self.assertEqual(self.client.get(f"/profile/{user_b_id}/").status_code, 403)
        self.assertEqual(self.client.get(f"/history/{user_b_id}/").status_code, 403)

        own_profile = self.client.post(
            "/profile/",
            {"allergies": "Süt,Gluten", "diseases": "Çölyak"},
            format="json",
        )
        self.assertEqual(own_profile.status_code, 200)

        get_profile = self.client.get("/profile/")
        self.assertEqual(get_profile.status_code, 200)
        self.assertEqual(get_profile.data["allergies"], "Süt,Gluten")
        self.assertEqual(get_profile.data["diseases"], "Çölyak")

    def test_logout_revokes_token(self):
        res = self.client.post(
            self.register_url,
            {"username": "logout_user", "password": "secret123"},
            format="json",
        )
        token = res.data["token"]
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {token}")
        self.assertEqual(self.client.post(self.logout_url).status_code, 200)
        self.assertEqual(self.client.get("/profile/").status_code, 401)


class OcrSingletonTests(SimpleTestCase):
    def setUp(self):
        ocr_service._ocr_reader = None

    def tearDown(self):
        ocr_service._ocr_reader = None

    def test_get_ocr_reader_initializes_only_once(self):
        mock_reader_cls = MagicMock(side_effect=[object(), object()])
        fake_easyocr = SimpleNamespace(Reader=mock_reader_cls)

        with patch.dict(sys.modules, {"easyocr": fake_easyocr}):
            first = ocr_service.get_ocr_reader()
            second = ocr_service.get_ocr_reader()

        self.assertIs(first, second)
        mock_reader_cls.assert_called_once_with(["tr", "en"], gpu=False)

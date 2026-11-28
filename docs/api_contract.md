# API Sözleşmesi (`docs/api_contract.md`)

Bu doküman, **Şevval (G1)** ve **Zeynep (G2)** arasındaki istemci-sunucu entegrasyonunu standartlaştırmak ve paralel geliştirmede çakışmaları önlemek için hazırlanmıştır.

---

## 1. Genel Kurallar

- **Base URL:** Ortam değişkeni ile verilir (`--dart-define=API_URL=http://10.0.2.2:8000/`).
- **Kimlik Doğrulama Header'ı:** Korumalı endpoint'lerde zorunludur:
  ```http
  Authorization: Token <user_token>
  ```
- **Standart Hata Yanıtı:**
  ```json
  {
    "durum": "hata",
    "mesaj": "Açıklayıcı hata mesajı"
  }
  ```

---

## 2. Kimlik Doğrulama Endpoint'leri (Public)

### `POST /register/`
- **İstek:** `{"username": "sevval", "password": "****", "allergies": "", "diseases": ""}`
- **Yanıt (`201 Created`):**
  ```json
  {
    "durum": "basarili",
    "token": "9944b09199c62bcf9418ad846dd0e4bbdfc6ee4b",
    "user_id": 1,
    "username": "sevval",
    "allergies": "",
    "diseases": ""
  }
  ```

### `POST /login/`
- **İstek:** `{"username": "sevval", "password": "****"}`
- **Yanıt (`200 OK`):**
  ```json
  {
    "durum": "basarili",
    "token": "9944b09199c62bcf9418ad846dd0e4bbdfc6ee4b",
    "user_id": 1,
    "username": "sevval",
    "allergies": "Gluten,Süt",
    "diseases": "Diyabet"
  }
  ```

---

## 3. Profil ve Geçmiş Endpoint'leri (`Authorization: Token ...` Zorunlu)

> Not: Güvenlik gereği yalnızca token sahibinin kendi verisine erişilebilir (başka `user_id` için `403 Forbidden` döner). Token üzerinden doğrudan erişim için `GET/POST /profile/` ve `GET /history/` de desteklenir.

### `GET /profile/` veya `GET /profile/<user_id>/`
- **Yanıt (`200 OK`):**
  ```json
  {
    "durum": "basarili",
    "user_id": 1,
    "username": "sevval",
    "allergies": "Gluten,Süt",
    "diseases": "Diyabet"
  }
  ```

### `POST /profile/` veya `POST /profile/<user_id>/`
- **İstek:** `{"allergies": "Gluten,Süt", "diseases": "Diyabet"}`
- **Yanıt (`200 OK`):** `{"durum": "basarili", "mesaj": "Profil güncellendi."}`

### `GET /history/` veya `GET /history/<user_id>/`
- **Yanıt (`200 OK`):**
  ```json
  {
    "durum": "basarili",
    "history": [
      {
        "id": 12,
        "date": "2026-11-28 14:30",
        "product_name": "Bisküvi",
        "health_score": 65,
        "allergens_found": "Gluten",
        "is_safe": false
      }
    ]
  }
  ```

---

## 4. Analiz Endpoint'leri (`Authorization: Token ...` Zorunlu)

### `POST /upload/` (`multipart/form-data`)
- **Alanlar:** `file` (görsel dosyası)
- **Yanıt (`200 OK`):**
  ```json
  {
    "durum": "basarili",
    "veri": {
      "source": "LOCAL_OCR_NLP",
      "raw_text": "İçindekiler: Buğday unu, şeker...",
      "data": {
        "product_name": "OCR Taraması",
        "icerikler": [
          {
            "isim": "Buğday Unu",
            "miktar": null,
            "kategori": "Tahıl",
            "risk_seviyesi": "Düşük"
          }
        ],
        "icerikler_tablosu": [
          {
            "bilesen": "Buğday Unu",
            "miktar_g": 50.0,
            "oran_yuzde": 50.0,
            "kategori": "Tahıl",
            "risk_seviyesi": "Düşük"
          }
        ],
        "besinler": {
          "Enerji (kcal)": "450",
          "Şeker (g)": "18.5",
          "Yağ (g)": "15.0",
          "Doymuş Yağ (g)": "6.2",
          "Karbonhidrat (g)": "68.0",
          "Protein (g)": "7.5",
          "Tuz (g)": "0.8"
        },
        "alerjenler": ["Gluten"],
        "saglik_puani": 65,
        "saglik_yorumu": "Orta düzeyde riskli maddeler içeriyor.",
        "is_safe": false,
        "hayati_uyari": ["Buğday Unu (Alerjen Uyarı)"]
      }
    }
  }
  ```

### `POST /barcode/` (`application/json`)
- **İstek:** `{"barcode": "8690504012345"}`
- **Yanıt (`200 OK`):** `POST /upload/` ile aynı `veri` şeması (`"source": "BARCODE"`).

### `GET /products/popular/` (Public; token varsa kişiselleştirilmiş)
- **Yanıt (`200 OK`):** `{"durum": "basarili", "products": [...]}`
- **Standartlaştırma Hedefi (1. Ay → 2. Ay):** Tüm ürünlerde `saglik_puani` tamsayı (`int`, 0–100) olmalıdır.

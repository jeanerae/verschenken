# Verschenken — iOS Ürün & Mimari Planı

## 1. Vizyon
Kullanılabilir eşyaların çöpe gitmesini önleyen, sıfır sürtünmeli, tamamen anonim, konum tabanlı iOS **"Zu verschenken"** keşif uygulaması.
- **Kayıt yok, profil yok, kategori yok, açıklama metni yok.**
- **Renk Kimliği:** Kirli Sarı (`#D4A83C`) & Bordomsu Koyu Kırmızı (`#7A1625`).
- **Uygulama İkonu:** Kirli sarı zeminde iç içe geçmiş koyu kırmızı dart tahtası/radar çemberleri, merkezde karton koli.
- **Diller:** Almanca (`de`), Türkçe (`tr`), İngilizce (`en`).

---

## 2. Temel Kullanıcı Akışları

### A) Keşfet (Ana Ekran)
- Uygulama açılır açılmaz kayıt sormadan **sonsuz dikey kaydırma** ile yakındaki ilanlar (fotoğraf / kısa video) gösterilir.
- Üstte **km yarıçap seçici** (`1`, `3`, `5`, `10`, `20 km`), **Harita / Akış** geçişi ve hızlı dil seçici bulunur.
- Her kartın altında konum bilgisi yer alır:
  - **Sokakta:** `Straße Hausnummer · PLZ Stadt` + gerçek mesafe.
  - **Evde:** Gizlilik gereği kapı numarası gizli (`PLZ Stadt` + yaklaşık mesafe).

### B) Paylaş (`+` — 2 Adım)
1. Fotoğraf çek veya kısa video (maks. 15 sn) kaydet (veya galeriden seç).
2. **`Sokakta`** mı **`Evde`** mi seç → **`Konumumu Bul`** ile otomatik `Straße, Nr, PLZ, Stadt` doldur (elle düzenlenebilir) → **Paylaş**. Açıklama alanı yok.

### C) Sokak Modu (Hızlı Alma + AirTag Tarzı Bulucu)
- **Mesajlaşma yok.**
- **AirTag Tarzı Bulucu (Finder):** Canlı iPhone pusula oku + metre sayacı + Haptic titreşim + Apple Maps seçeneği.
- **Son 15 metrede akıllı geçiş:** GPS sapmasını telafi etmek için *"Yakınındasın — etrafına bak"* ekranına geçerek fotoğrafı ve sokak numarasını büyütür.
- **Konuma Dayalı Güncelleme (≤ 100 m):**
  - **`Hepsi Alındı`:** İlanı sistemden kaldırır.
  - **`Kalanları Çek`:** Kutu/eşyaların bir kısmı alındıysa yeni fotoğraf/video ile ilanı günceller.
- **Uzaklaşınca Bildirim (Geofence Exit):** Yol tarifine çıkıp eşyanın yanına giden ama işaretlemeden uzaklaşan kullanıcıya kilit ekranı bildirimi gider (`Evet, Aldım` / `Kalanları Çek` / `Hâlâ Orada`). "Always" konum izni yoksa tahmini süreye dayalı yedek zamanlayıcı çalışır.

### D) Ev Modu (Tam Anonim Sohbet + Rezerve)
- Cihaz Keychain'inde saklanan anonim kimlik (isim, telefon, e-posta yok).
- Alıcı tek tıkla mesaj atar (*"Ne zaman gelip alabilirim?"*).
- İlan sahibi sohbet içinde tek tıkla:
  - **`Rezerve Et` / `Rezerveyi Kaldır`** (yeni mesajları durdurur),
  - **`Adresi Paylaş`** (özel adresi sadece o sohbete atar),
  - **`Verildi / Kaldır`** (ilanı ve bağlı sohbetleri sistemden siler).
- App Store Guideline 1.2 uyumu için anonim **Şikayet Et (Melden)** ve **Engelle (Blockieren)** aksiyonları bulunur.

---

## 3. Teknik Mimari (Aşama 1 → Aşama 2)
- **Aşama 1 (Mevcut):** SwiftUI (iOS 17+), MapKit, CoreLocation (`CLHeading` + `CLCircularRegion`), AVKit, PhotosUI, UserNotifications, Keychain. Gerçekçi test verileri + Simülatör mesafe/geofence test kontrolü ile anında çalıştırılabilir.
- **Aşama 2 (Sonraki Adım):** `ListingRepository` ve `ChatRepository` protokollerinin arkasına **Firebase (Anonymous Auth + Firestore + Storage + Cloud Messaging)** veya **Supabase** bağlanarak çok kullanıcılı canlı yayına geçiş.

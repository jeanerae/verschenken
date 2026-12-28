# Verschenken — App Store & Apple CloudKit Yayın Rehberi (0 € Bütçe)

Uygulama artık **Apple CloudKit** (Public Database), sadece hafif sıkıştırılmış fotoğraf (`~150 KB`), `#if DEBUG` ile gizlenmiş test araçları ve App Store Guideline 1.2 (Şikayet Et / Engelle) uyumuyla App Store gönderimine hazır.

---

## Adım 1 — Xcode'da iCloud / CloudKit Yetkisini Doğrula (1 dk)
1. `Verschenken.xcodeproj` dosyasını Xcode'da aç.
2. **Verschenken (Target) → Signing & Capabilities** sekmesine gir.
3. **iCloud** kutucuğunda **CloudKit** seçili ve **`iCloud.com.verschenken.app`** işaretli olsun (kırmızı görünürse sağdaki yenileme ikonuna bas; Xcode otomatik oluşturur).
4. Aynı sekmede **Push Notifications** ve **Background Modes → Remote notifications** aktif olsun.

---

## Adım 2 — CloudKit Dashboard'da İlk Test & Şemayı Canlıya (Production) Al (3 dk)
> **Çok Önemli:** App Store'dan indirilen uygulama CloudKit'in **Production** ortamını kullanır. Şemayı Production'a aktarmazsan App Store'daki kullanıcılar ilan göremez!

1. Önce iPhone'unda Xcode'dan **`Cmd + R`** ile çalıştır:
   - 1 tane `Auf der Straße` ve 1 tane `Zuhause` fotoğrafı paylaş.
   - Bir `Zuhause` ilanına mesaj gönder.
   *(Bu işlem CloudKit **Development** ortamında `Listing`, `ChatThread`, `ChatMessage` tablolarını otomatik oluşturur!)*
2. Tarayıcıdan [CloudKit Console](https://icloud.developer.apple.com) adresine gir → **`iCloud.com.verschenken.app`** → **Schema → Indexes** kısmında şu alanların **Queryable / Sortable** olduğundan emin ol:
   - **`Listing`:**
     - `location`: **Queryable** (km yarıçapı sorgusu için şart!)
     - `lastUpdatedAt`: **Sortable**
     - `createdAt`: **Sortable**
     - `ownerID`: **Queryable**
   - **`ChatThread`:**
     - `ownerID`, `seekerID`, `listingRecordName`: **Queryable**
     - `updatedAt`: **Sortable**
   - **`ChatMessage`:**
     - `threadRecordName`, `recipientID`: **Queryable**
     - `sentAt`: **Sortable**
3. Sol üstten **Deploy Schema Changes…** butonuna bas → Development şemasını **Production** ortamına kopyala. Bitti!

---

## Adım 3 — Ücretsiz Gizlilik Politikası Linki (0 €)
- `web/privacy-policy.html` dosyasındaki örnek e-posta adresini kendi iletişim adresinle güncelle.
- Bu tek HTML dosyasını ücretsiz **GitHub Pages** veya **Cloudflare Pages**'e yükle ve çıkan URL'yi App Store Connect'teki **Privacy Policy URL** alanına yapıştır.

---

## Adım 4 — App Store Connect Ayarları & Gönderim
1. **App Privacy (Gizlilik Etiketleri):**
   - **Location (Precise Location):** App Functionality — *Not linked to user, Not used for tracking*
   - **User Content (Photos, Messages):** App Functionality — *Not linked to user, Not used for tracking*
2. **Age Rating:** Kullanıcı üretimi içerik (foto/sohbet) ve `Melden / Blockieren` mevcut olduğu için genellikle **12+** uygundur.
3. **App Review Notu (Review Notes):**
   > *"Verschenken requires no account creation and works 100% anonymously via iCloud CloudKit. Users can browse free nearby items immediately. Street items unlock pickup/update confirmation within 100m. Indoor items use anonymous 1-to-1 chat with Report & Block moderation controls."*
4. Xcode üst menüden hedefi **`Any iOS Device (arm64)`** seç → **`Product → Archive`** → **Distribute App → App Store Connect** → önce **TestFlight**'ta 2 iPhone ile canlı test et, sonra **Submit for Review**!

import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case de = "de"
    case tr = "tr"
    case en = "en"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .de: return "DE"
        case .tr: return "TR"
        case .en: return "EN"
        }
    }

    var displayName: String {
        switch self {
        case .de: return "Deutsch"
        case .tr: return "Türkçe"
        case .en: return "English"
        }
    }

    static var systemDefault: AppLanguage {
        for preferred in Locale.preferredLanguages {
            let code = String(preferred.prefix(2)).lowercased()
            if let matched = AppLanguage(rawValue: code) {
                return matched
            }
        }
        return .en
    }
}

/// Automatically follows the iOS system language (Deutsch / Türkçe / English).
@MainActor
final class L10n: ObservableObject {
    static let shared = L10n()

    @Published private(set) var language: AppLanguage

    private init() {
        self.language = AppLanguage.systemDefault
        NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.language = AppLanguage.systemDefault
                NotificationManager.shared.registerCategories()
            }
        }
    }

    func t(_ de: String, tr: String, en: String) -> String {
        switch language {
        case .de: return de
        case .tr: return tr
        case .en: return en
        }
    }

    // MARK: - Navigation & Tabs
    var appName: String { "Verschenken" }
    var tabDiscover: String { t("Entdecken", tr: "Keşfet", en: "Discover") }
    var tabChats: String { t("Nachrichten", tr: "Sohbet", en: "Chats") }
    var radiusLabel: String { t("Umkreis", tr: "Yarıçap", en: "Radius") }
    var feedMode: String { t("Feed", tr: "Akış", en: "Feed") }
    var mapMode: String { t("Karte", tr: "Harita", en: "Map") }
    var allFilter: String { t("Alle", tr: "Tümü", en: "All") }

    // MARK: - Listing Modes & Status
    var modeStreet: String { t("Auf der Straße", tr: "Sokakta", en: "On the street") }
    var modeStreetShort: String { t("Straße", tr: "Sokakta", en: "Street") }
    var modeHome: String { t("Zuhause", tr: "Evde", en: "At home") }
    var modeHomeShort: String { t("Zuhause", tr: "Evde", en: "Home") }

    var streetHint: String {
        t("Genaue Adresse sichtbar • Kein Chat nötig",
          tr: "Tam adres görünür • Mesaj gerekmez",
          en: "Exact address visible • No chat needed")
    }
    var homeHint: String {
        t("Hausnummer verborgen • Anonymer Chat zur Abholung",
          tr: "Kapı numarası gizli • Anonim sohbetle teslim",
          en: "House number hidden • Anonymous chat for pickup")
    }

    var reservedBadge: String { t("Reserviert", tr: "Rezerve", en: "Reserved") }
    var updatedRecently: String { t("Aktualisiert", tr: "Güncellendi", en: "Updated") }
    var exactAddressInChat: String {
        t("Genaue Adresse im Chat", tr: "Tam adres sohbette", en: "Exact address in chat")
    }
    var noListingsInRadius: String {
        t("Noch nichts in diesem Umkreis.\nErhöhe den Radius oder teile das erste Fundstück!",
          tr: "Bu yarıçapta henüz ilan yok.\nMesafeyi artır veya ilk eşyayı sen paylaş!",
          en: "Nothing in this radius yet.\nIncrease the radius or share the first find!")
    }
    var loadingMore: String {
        t("Weitere Fundstücke im Umkreis…", tr: "Yakındaki diğer ilanlar yükleniyor…", en: "Loading more nearby finds…")
    }

    // MARK: - Actions
    var findWithRadar: String { t("Radar-Finder", tr: "Bulucu (Radar)", en: "Radar Finder") }
    var openMaps: String { t("Apple Karten", tr: "Apple Harita", en: "Apple Maps") }
    var messageOwner: String { t("Nachricht senden", tr: "Mesaj At", en: "Send Message") }
    var reservedCannotMessage: String {
        t("Aktuell reserviert", tr: "Şu an rezerve", en: "Currently reserved")
    }
    var markAllPickedUp: String { t("Alles abgeholt", tr: "Hepsi Alındı", en: "All picked up") }
    var photoRemaining: String { t("Rest fotografieren", tr: "Kalanları Çek", en: "Photo remaining") }
    var markGivenRemove: String { t("Abgegeben / Entfernen", tr: "Verildi / Kaldır", en: "Given / Remove") }
    var reserveListing: String { t("Reservieren", tr: "Rezerve Et", en: "Reserve") }
    var cancelReserve: String { t("Reservierung aufheben", tr: "Rezerveyi Kaldır", en: "Unreserve") }
    var shareAddressInChat: String { t("Adresse im Chat teilen", tr: "Adresi Paylaş", en: "Share Address") }

    // MARK: - Proximity & Geofence
    func proximityLockedHint(_ meters: Int) -> String {
        t("Abgeholt / Rest-Foto wird unter 100 m freigeschaltet (aktuell \(meters) m)",
          tr: "Alındı / Kalanları Çek 100 m içinde açılır (şu an \(meters) m)",
          en: "Picked up / Update unlocks within 100 m (currently \(meters) m)")
    }
    var proximityUnlockedHint: String {
        t("Du bist vor Ort! Markiere als abgeholt oder aktualisiere das Foto.",
          tr: "Konumdasın! Hepsini aldıysan kaldır ya da kalanların fotosunu çek.",
          en: "You're on site! Mark as picked up or snap what's left.")
    }

    // MARK: - AirTag Finder
    var finderTitle: String { t("Fundstück-Finder", tr: "Eşya Bulucu", en: "Item Finder") }
    var finderArrivedTitle: String { t("Du bist ganz nah!", tr: "Yakınındasın!", en: "You're right here!") }
    var finderArrivedSubtitle: String {
        t("Schau dich um — vergleiche mit dem Foto und der Hausnummer.",
          tr: "Etrafına bak — fotoğraf ve kapı numarasıyla karşılaştır.",
          en: "Look around — match the photo and house number.")
    }
    var finderWalkTowardArrow: String {
        t("Folge dem Pfeil zum Fundstück", tr: "Eşyaya doğru oku takip et", en: "Follow the arrow to the item")
    }
    var finderTrackingActive: String {
        t("Weg-Erinnerung aktiv: Wenn du den Ort verlässt, erinnern wir dich ans Abhaken.",
          tr: "Hatırlatma aktif: Konumdan uzaklaşırsan 'Aldın mı?' bildirimi gelir.",
          en: "Exit reminder active: We'll ping you if you leave without updating.")
    }

    // MARK: - Post Flow
    var postStep1Title: String { t("Foto aufnehmen", tr: "Fotoğraf Çek", en: "Take a Photo") }
    var postStep2Title: String { t("Wo ist der Gegenstand?", tr: "Eşya Nerede?", en: "Where is the item?") }
    var updateRemainingTitle: String { t("Rest aktualisieren", tr: "Kalanları Güncelle", en: "Update Remaining Items") }
    var takePhotoVideo: String { t("Kamera öffnen", tr: "Kamerayı Aç", en: "Open Camera") }
    var pickFromLibrary: String { t("Aus Mediathek wählen", tr: "Galeriden Seç", en: "Choose from Library") }
    var findMyLocation: String { t("Meinen Standort finden", tr: "Konumumu Bul", en: "Find My Location") }
    var locating: String { t("Standort wird ermittelt…", tr: "Konum bulunuyor…", en: "Locating…") }
    var fieldStreet: String { t("Straße", tr: "Sokak / Cadde", en: "Street") }
    var fieldHouseNumber: String { t("Nr.", tr: "No", en: "No.") }
    var fieldPostalCode: String { t("PLZ", tr: "Posta Kodu", en: "Postal Code") }
    var fieldCity: String { t("Stadt", tr: "Şehir", en: "City") }
    var publishButton: String { t("Jetzt teilen", tr: "Paylaş", en: "Share Now") }
    var updateNowButton: String { t("Foto aktualisieren", tr: "Durumu Güncelle", en: "Update Photo") }
    var nextStep: String { t("Weiter", tr: "Devam", en: "Next") }
    var cancel: String { t("Abbrechen", tr: "Vazgeç", en: "Cancel") }
    var close: String { t("Schließen", tr: "Kapat", en: "Close") }

    // MARK: - Anonymous Chat & Safety
    var myChatsSegment: String { t("Chats", tr: "Sohbetler", en: "Chats") }
    var myPostsSegment: String { t("Meine Funde", tr: "Paylaştıklarım", en: "My Posts") }
    var anonymousNotice: String {
        t("100 % anonym • Keine Namen, keine Telefonnummern. Der Chat wird gelöscht, sobald der Gegenstand abgeholt wurde.",
          tr: "%100 anonim • İsim veya numara yok. Eşya alındığında sohbet otomatik silinir.",
          en: "100% anonymous • No names or numbers. Chat is deleted automatically once picked up.")
    }
    var anonymousOwner: String { t("Anbieter (Anonym)", tr: "İlan Sahibi (Anonim)", en: "Giver (Anonymous)") }
    func anonymousSeeker(_ num: Int) -> String {
        t("Interessent #\(num)", tr: "Arayan #\(num)", en: "Seeker #\(num)")
    }
    var quickMsg1: String { t("Hallo! Ist es noch da?", tr: "Merhaba, hâlâ duruyor mu?", en: "Hi! Is it still available?") }
    var quickMsg2: String { t("Wann kann ich es abholen?", tr: "Ne zaman gelip alabilirim?", en: "When can I pick it up?") }
    var quickMsg3: String { t("Bin in 20 Min. da!", tr: "20 dakikaya oradayım!", en: "I can be there in 20 min!") }
    var messagePlaceholder: String { t("Nachricht schreiben…", tr: "Mesaj yaz…", en: "Write a message…") }
    var noChatsYet: String {
        t("Noch keine Nachrichten.\nBei „Zuhause“-Artikeln kannst du anonym schreiben.",
          tr: "Henüz sohbet yok.\n'Evde' ilanlarına anonim mesaj atabilirsin.",
          en: "No chats yet.\nMessage anonymously on 'At home' items.")
    }
    var noMyPostsYet: String {
        t("Du hast noch nichts geteilt.\nTippe unten auf +, um loszulegen!",
          tr: "Henüz bir şey paylaşmadın.\nBaşlamak için alttaki + butonuna bas!",
          en: "You haven't shared anything yet.\nTap + below to get started!")
    }

    // MARK: - App Store Guideline 1.2 (Report & Block)
    var reportAction: String { t("Melden", tr: "Şikayet Et", en: "Report") }
    var blockUserAction: String { t("Nutzer blockieren", tr: "Kullanıcıyı Engelle", en: "Block User") }
    var reportedConfirmation: String {
        t("Danke! Meldung wurde anonym übermittelt.",
          tr: "Teşekkürler! Şikayetin anonim olarak iletildi.",
          en: "Thanks! Your report was submitted anonymously.")
    }

    // MARK: - CloudKit & Privacy Info
    var iCloudRequiredMessage: String {
        t("Bitte melde dich in den iPhone-Einstellungen bei iCloud an, um Fundstücke zu teilen oder Nachrichten zu senden.",
          tr: "Eşya paylaşmak veya mesaj göndermek için lütfen iPhone Ayarları'ndan iCloud hesabına giriş yap.",
          en: "Please sign in to iCloud in iPhone Settings to share items or send messages.")
    }
    var photoUploadErrorMessage: String {
        t("Foto konnte nicht vorbereitet werden. Bitte versuche es erneut.",
          tr: "Fotoğraf hazırlanamadı. Lütfen tekrar dene.",
          en: "Could not prepare the photo. Please try again.")
    }
    var itemAlreadyGoneMessage: String {
        t("Dieser Gegenstand wurde bereits abgeholt.",
          tr: "Bu eşya zaten alınmış.",
          en: "This item has already been picked up.")
    }
    var privacyInfoTitle: String { t("Datenschutz & Info", tr: "Gizlilik & Bilgi", en: "Privacy & Info") }
    var privacyPolicyLink: String { t("Datenschutzerklärung öffnen", tr: "Gizlilik Politikası", en: "Privacy Policy") }
    var privacySummary: String {
        t("Verschenken speichert weder Namen noch E-Mail-Adressen oder Telefonnummern. Fotos und anonyme Chats werden automatisch gelöscht, sobald ein Fundstück abgeholt wird.",
          tr: "Verschenken isim, e-posta veya telefon numarası saklamaz. Fotoğraflar ve anonim sohbetler eşya alındığında otomatik olarak silinir.",
          en: "Verschenken stores no names, emails, or phone numbers. Photos and anonymous chats are automatically deleted once an item is picked up.")
    }
    var blockedUsersCountTitle: String {
        t("Blockierte Nutzer", tr: "Engellenen Kullanıcılar", en: "Blocked Users")
    }
    var unblockAllAction: String {
        t("Alle Blockierungen aufheben", tr: "Tüm Engelleri Kaldır", en: "Unblock All")
    }
    var syncingLabel: String { t("Wird aktualisiert…", tr: "Güncelleniyor…", en: "Updating…") }
    var manageOwnListing: String { t("Verwalten", tr: "Yönet", en: "Manage") }
    var openSettingsAction: String { t("Einstellungen öffnen", tr: "Ayarları Aç", en: "Open Settings") }
    var okAction: String { "OK" }
    var noticeTitle: String { t("Hinweis", tr: "Bilgi", en: "Notice") }
    var locationUnavailableHint: String {
        t("Standort nicht verfügbar. Du kannst die Adresse einfach manuell eingeben oder den Standort in den Einstellungen erlauben.",
          tr: "Konum alınamadı. Adresi elle girebilir veya iPhone Ayarları'ndan konum izni verebilirsin.",
          en: "Location unavailable. You can enter the address manually or enable Location access in Settings.")
    }
    var communityRulesTitle: String { t("Community-Regeln", tr: "Topluluk Kuralları", en: "Community Guidelines") }
    var communityRulesSummary: String {
        t("Nur kostenlose, legale Gegenstände teilen. Unangemessene Inhalte oder Belästigung sind verboten – gemeldete Einträge werden sofort ausgeblendet und innerhalb von 24 Stunden geprüft.",
          tr: "Yalnızca ücretsiz ve yasal eşyalar paylaşılır. Uygunsuz içerik veya rahatsız edici mesajlar yasaktır — şikayet edilen içerikler anında gizlenir ve 24 saat içinde incelenir.",
          en: "Share only free, legal items. Objectionable content or abuse is prohibited — reported items are hidden immediately and reviewed within 24 hours.")
    }
    var supportLinkLabel: String { t("Support & Kontakt", tr: "Destek & İletişim", en: "Support & Contact") }

    // MARK: - Notifications
    var notifExitTitle: String { t("Hast du es mitgenommen? 📦", tr: "Eşyayı aldın mı? 📦", en: "Did you pick it up? 📦") }
    func notifExitBody(_ address: String) -> String {
        t("Du hast \(address) verlassen. Vergiss nicht, den Status für andere zu aktualisieren!",
          tr: "\(address) konumundan uzaklaştın. Başkaları boşuna gelmesin diye durumu güncellemeyi unutma!",
          en: "You left \(address). Don't forget to update the status so others know!")
    }
    var notifActionPickedUp: String { t("Ja, alles abgeholt", tr: "Evet, Aldım", en: "Yes, picked up") }
    var notifActionRemaining: String { t("Rest fotografieren", tr: "Kalanları Çek", en: "Photo remaining") }
    var notifActionStillThere: String { t("Noch da", tr: "Hâlâ Orada", en: "Still there") }

    // MARK: - Relative Time & Distance Formatting
    func relativeTime(since date: Date) -> String {
        let mins = max(1, Int(Date().timeIntervalSince(date) / 60))
        if mins < 60 {
            return t("vor \(mins) Min.", tr: "\(mins) dk önce", en: "\(mins)m ago")
        }
        let hours = mins / 60
        if hours < 24 {
            return t("vor \(hours) Std.", tr: "\(hours) sa önce", en: "\(hours)h ago")
        }
        let days = hours / 24
        return t("vor \(days) T.", tr: "\(days) g önce", en: "\(days)d ago")
    }

    private static let dateTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "dd.MM.yyyy · HH:mm"
        return df
    }()

    func formattedDateTime(_ date: Date) -> String {
        Self.dateTimeFormatter.string(from: date)
    }

    func formattedDistance(_ meters: Double, approximate: Bool = false) -> String {
        let prefix = approximate ? "~" : ""
        if meters < 1000 {
            let rounded = max(5, Int((meters / 5.0).rounded() * 5))
            return "\(prefix)\(rounded) m"
        } else {
            let km = meters / 1000.0
            return String(format: "%@%.1f km", prefix, km)
        }
    }
}

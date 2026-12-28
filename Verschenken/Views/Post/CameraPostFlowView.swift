import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Ultra-fast 2-step photo-only posting flow (no description box, lightweight JPEG compression):
/// - Step 1: Take photo or pick from library (resized to max 1200px @ 0.72 JPEG ≈ 120–180 KB).
/// - Step 2: Choose "Sokakta" vs "Evde", tap "Konumumu Bul" (or edit Straße/Nr/PLZ/Stadt), and publish.
/// Also handles 1-step "Kalanları Çek" photo update for an existing street listing.
struct CameraPostFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: VerschenkenStore
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var l10n: L10n

    /// If non-nil, we are updating the photo/video of an existing street listing ("Kalanları Çek")
    var updatingListingID: UUID? = nil

    @State private var step: Int = 1
    @State private var capturedMedia: ListingMedia?
    @State private var mode: ListingMode = .street
    @State private var street: String = ""
    @State private var houseNumber: String = ""
    @State private var postalCode: String = ""
    @State private var city: String = ""
    @State private var latitude: Double = LocationManager.defaultBerlinCoordinate.latitude
    @State private var longitude: Double = LocationManager.defaultBerlinCoordinate.longitude

    @State private var showCameraSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isPublishing = false
    @State private var modalErrorMessage: String?

    private var isUpdateMode: Bool { updatingListingID != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.backgroundGradient.ignoresSafeArea()

                if step == 1 {
                    captureStepView
                } else {
                    locationStepView
                }
            }
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if step == 2 && !isUpdateMode {
                        Button {
                            withAnimation { step = 1 }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(AppTheme.burgundy)
                        }
                    } else {
                        Button(l10n.cancel) { dismiss() }
                            .foregroundStyle(AppTheme.burgundy)
                    }
                }
            }
            .fullScreenCover(isPresented: $showCameraSheet) {
                SystemCameraPicker { media in
                    self.capturedMedia = media
                    if !isUpdateMode {
                        proceedToLocationStep()
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await handleLibrarySelection(newItem)
                }
            }
            .alert(l10n.noticeTitle, isPresented: Binding(
                get: { modalErrorMessage != nil },
                set: { if !$0 { modalErrorMessage = nil } }
            )) {
                if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    Button(l10n.openSettingsAction) {
                        UIApplication.shared.open(settingsURL)
                    }
                }
                Button(l10n.okAction, role: .cancel) {}
            } message: {
                Text(modalErrorMessage ?? "")
            }
        }
    }

    private var navigationTitleText: String {
        if isUpdateMode {
            return l10n.updateRemainingTitle
        }
        return step == 1 ? l10n.postStep1Title : l10n.postStep2Title
    }

    // MARK: - Step 1: Capture Photo or Short Video (max 15s)
    private var captureStepView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                if let media = capturedMedia {
                    ListingMediaView(media: media, aspectRatio: nil, cornerRadius: 22)
                        .frame(maxWidth: .infinity)
                        .frame(height: 320)
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(AppTheme.burgundy.opacity(0.25), lineWidth: 1.5)
                        )
                        .padding(.horizontal, 18)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(AppTheme.secondarySurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .stroke(AppTheme.borderStroke, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                            )

                        VStack(spacing: 14) {
                            ZStack {
                                TargetRadarRingsView(ringColor: AppTheme.ochre.opacity(0.35), ringCount: 3, lineWidth: 2.5)
                                    .frame(width: 104, height: 104)
                                Image(systemName: "camera.viewfinder")
                                    .font(.system(size: 38, weight: .bold))
                                    .foregroundStyle(AppTheme.brandText)
                            }

                            Text(l10n.postStep1Title)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.brandText)

                            Text(l10n.t("Einfach fotografieren • Keine Beschreibung nötig",
                                        tr: "Sadece fotoğraf çek • Açıklama yazmak yok",
                                        en: "Just snap a photo • No description needed"))
                                .font(.system(.caption, design: .rounded, weight: .medium))
                                .foregroundStyle(AppTheme.inkSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .padding(.horizontal, 18)
                }

                VStack(spacing: 10) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            showCameraSheet = true
                        } label: {
                            Label(l10n.takePhotoVideo, systemImage: "camera.fill")
                        }
                        .buttonStyle(BurgundyPrimaryButtonStyle())
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(l10n.pickFromLibrary, systemImage: "photo.on.rectangle.angled")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(AppTheme.onOchre)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(AppTheme.ochre)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(AppTheme.burgundy.opacity(0.35), lineWidth: 1.2)
                                    )
                            )
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            if let media = capturedMedia {
                Button {
                    if let targetID = updatingListingID {
                        Task {
                            isPublishing = true
                            let errorText = await store.updateListingMedia(listingID: targetID, newMedia: media)
                            isPublishing = false
                            if let errorText {
                                modalErrorMessage = errorText
                            } else {
                                dismiss()
                            }
                        }
                    } else {
                        proceedToLocationStep()
                    }
                } label: {
                    if isPublishing {
                        ProgressView().tint(AppTheme.onAccent)
                    } else {
                        Text(isUpdateMode ? l10n.updateNowButton : l10n.nextStep)
                    }
                }
                .buttonStyle(BurgundyPrimaryButtonStyle(isDisabled: isPublishing))
                .disabled(isPublishing)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(AppTheme.headerSurface)
            }
        }
    }

    // MARK: - Step 2: Street vs Home + Auto/Manual Location (No Description!)
    private var locationStepView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 18) {
                // Compact media preview
                if let media = capturedMedia {
                    HStack(spacing: 12) {
                        ListingMediaView(media: media, aspectRatio: 1, cornerRadius: 14)
                            .frame(width: 72, height: 72)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(mode == .street ? l10n.modeStreet : l10n.modeHome)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(AppTheme.brandText)
                            Text(mode == .street ? l10n.streetHint : l10n.homeHint)
                                .font(.system(.caption, design: .rounded, weight: .medium))
                                .foregroundStyle(AppTheme.inkSecondary)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(AppTheme.cardSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(AppTheme.borderStroke, lineWidth: 1)
                            )
                    )
                }

                // Mode Choice: Sokakta vs Evde
                HStack(spacing: 12) {
                    modeOptionCard(
                        selected: mode == .street,
                        icon: "road.lanes",
                        title: l10n.modeStreet,
                        subtitle: l10n.streetHint
                    ) {
                        withAnimation(.spring(response: 0.22)) { mode = .street }
                    }

                    modeOptionCard(
                        selected: mode == .home,
                        icon: "house.fill",
                        title: l10n.modeHome,
                        subtitle: l10n.homeHint
                    ) {
                        withAnimation(.spring(response: 0.22)) { mode = .home }
                    }
                }

                // Auto Locate Button
                Button {
                    Task { await autoFillLocation(showErrorIfUnavailable: true) }
                } label: {
                    HStack(spacing: 8) {
                        if locationManager.isLocatingAddress {
                            ProgressView()
                                .tint(AppTheme.onOchre)
                        } else {
                            Image(systemName: "location.fill")
                        }
                        Text(locationManager.isLocatingAddress ? l10n.locating : l10n.findMyLocation)
                    }
                }
                .buttonStyle(OchreSecondaryButtonStyle())

                // Address Fields: Straße, Nr., PLZ, Stadt
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        styledField(l10n.fieldStreet, text: $street)
                        styledField(l10n.fieldHouseNumber, text: $houseNumber)
                            .frame(width: 92)
                    }
                    HStack(spacing: 10) {
                        styledField(l10n.fieldPostalCode, text: $postalCode)
                            .keyboardType(.numberPad)
                            .frame(width: 118)
                        styledField(l10n.fieldCity, text: $city)
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(AppTheme.cardSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(AppTheme.borderStroke, lineWidth: 1)
                        )
                )

                // Publish Button
                Button {
                    Task { await publishListing() }
                } label: {
                    if isPublishing {
                        ProgressView().tint(AppTheme.onAccent)
                    } else {
                        Label(l10n.publishButton, systemImage: "paperplane.fill")
                    }
                }
                .buttonStyle(BurgundyPrimaryButtonStyle(isDisabled: !canPublish || isPublishing))
                .disabled(!canPublish || isPublishing)
                .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
    }

    private var canPublish: Bool {
        capturedMedia != nil &&
        !street.trimmingCharacters(in: .whitespaces).isEmpty &&
        !city.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func modeOptionCard(
        selected: Bool,
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(selected ? AppTheme.onAccent : AppTheme.ochre)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(selected ? AppTheme.ochreBright : AppTheme.inkSecondary.opacity(0.4))
                }
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(selected ? AppTheme.onAccent : AppTheme.ink)
                Text(subtitle)
                    .font(.system(.caption2, design: .rounded, weight: .medium))
                    .foregroundStyle(selected ? AppTheme.onAccent.opacity(0.86) : AppTheme.inkSecondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(selected ? AppTheme.burgundy : AppTheme.cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(selected ? AppTheme.ochre : AppTheme.borderStroke, lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func styledField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(AppTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.inputSurface)
            )
    }

    private func proceedToLocationStep() {
        withAnimation { step = 2 }
        if street.isEmpty {
            Task { await autoFillLocation(showErrorIfUnavailable: false) }
        }
    }

    private func autoFillLocation(showErrorIfUnavailable: Bool) async {
        guard let addr = await locationManager.reverseGeocodeCurrentLocation() else {
            if showErrorIfUnavailable {
                modalErrorMessage = l10n.locationUnavailableHint
            }
            return
        }
        street = addr.street
        houseNumber = addr.houseNumber
        postalCode = addr.postalCode
        city = addr.city
        latitude = addr.latitude
        longitude = addr.longitude
    }

    private func publishListing() async {
        guard let media = capturedMedia else { return }
        isPublishing = true
        defer { isPublishing = false }

        let draft = AddressInfo(
            street: street.trimmingCharacters(in: .whitespaces),
            houseNumber: houseNumber.trimmingCharacters(in: .whitespaces),
            postalCode: postalCode.trimmingCharacters(in: .whitespaces),
            city: city.trimmingCharacters(in: .whitespaces),
            latitude: latitude,
            longitude: longitude
        )
        let resolved = await locationManager.forwardGeocode(draft)
        if let errorText = await store.createListing(mode: mode, media: media, address: resolved) {
            modalErrorMessage = errorText
        } else {
            dismiss()
        }
    }

    private func handleLibrarySelection(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let savedURL = PhotoCompressor.saveCompressedJPEG(image) else { return }
        capturedMedia = ListingMedia(localFileURL: savedURL)
    }
}

/// Resizes photos to max 1200 px and compresses to JPEG (~120–180 KB) for near-zero storage & bandwidth cost.
enum PhotoCompressor {
    static func saveCompressedJPEG(_ image: UIImage, maxDimension: CGFloat = 1200, quality: CGFloat = 0.72) -> URL? {
        let resized = resize(image, maxDimension: maxDimension)
        guard let data = resized.jpegData(compressionQuality: quality) else { return nil }
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            return nil
        }
    }

    private static func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

// MARK: - Native UIKit Camera Picker (Photo Only)
private struct SystemCameraPicker: UIViewControllerRepresentable {
    let onPicked: (ListingMedia) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: SystemCameraPicker
        init(_ parent: SystemCameraPicker) { self.parent = parent }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage,
               let fileURL = PhotoCompressor.saveCompressedJPEG(image) {
                parent.onPicked(ListingMedia(localFileURL: fileURL))
            }
            parent.dismiss()
        }
    }
}

//
//  MonthDetailView.swift
//  Zappe
//
//  Tinder-style sorting screen for a month's photos and videos.
//

import SwiftUI
import Photos

struct MonthDetailView: View {
    let section: MonthSection
    var onCompleted: (() -> Void)? = nil

    @EnvironmentObject private var library: PhotoLibraryService
    @EnvironmentObject private var progressStore: ProgressStore
    @Environment(\.dismiss) private var dismiss

    @State private var assets: [PHAsset] = []
    @State private var currentIndex: Int = 0
    @State private var currentImage: UIImage? = nil
    @State private var zappedPhotos: [PHAsset] = []
    @State private var keepPhotos: [PHAsset] = []

    @State private var isLoading: Bool = true
    @State private var isDownloadingFromCloud: Bool = false
    @State private var loadFailed: Bool = false
    @State private var isDeleting: Bool = false
    @State private var freedBytes: Int64? = nil
    @State private var imageRequestID: PHImageRequestID?

    // Drag gesture states
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging: Bool = false
    @State private var didCrossThreshold: Bool = false

    // Full screen preview
    @State private var previewItem: PreviewItem? = nil

    private struct PreviewItem: Identifiable {
        let asset: PHAsset
        var id: String { asset.localIdentifier }
    }

    private var currentAsset: PHAsset? {
        currentIndex < assets.count ? assets[currentIndex] : nil
    }

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground).ignoresSafeArea()

            if isLoading && assets.isEmpty {
                ProgressView("MonthDetailView_LoadingLabel")
                    .font(.headline)
            } else if let freedBytes {
                deletionResultView(freedBytes: freedBytes)
            } else if currentIndex < assets.count {
                sortingView
            } else {
                summaryView
            }
        }
        .navigationTitle(section.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .fontWeight(.semibold)
                }
            }
        }
        .fullScreenCover(item: $previewItem) { item in
            FullScreenMediaView(asset: item.asset)
        }
        .onAppear {
            if assets.isEmpty { loadAssets() }
        }
    }

    // MARK: - Sorting view

    private var sortingView: some View {
        VStack(spacing: 16) {
            // Progress
            VStack(spacing: 8) {
                ProgressView(value: Double(currentIndex), total: Double(max(assets.count, 1)))
                    .tint(.accentColor)
                Text("\(currentIndex + 1)/\(assets.count)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            Spacer()

            cardStack

            Spacer()

            actionButtons
                .padding(.bottom, 12)
        }
        .padding(.horizontal)
    }

    private var cardStack: some View {
        ZStack {
            // Peek of the next card for depth
            if currentIndex + 1 < assets.count {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
                    .frame(maxWidth: 340, maxHeight: 440)
                    .scaleEffect(0.92)
                    .offset(y: 16)
                    .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
            }

            // Current card
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(.secondarySystemBackground))

                if let image = currentImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if loadFailed {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.orange)
                        Text("MonthDetailView_LoadFailedLabel")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    ProgressView()
                }

                if isDownloadingFromCloud {
                    cloudDownloadOverlay
                }

                if currentAsset?.mediaType == .video {
                    playOverlay
                }
            }
            .frame(maxWidth: 340, maxHeight: 440)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
            .overlay(swipeLabel(text: "MonthDetailView_ZappeButtonTitle", color: .red, show: dragOffset.width < -40), alignment: .topTrailing)
            .overlay(swipeLabel(text: "MonthDetailView_KeepButtonLabel", color: .green, show: dragOffset.width > 40), alignment: .topLeading)
            .offset(dragOffset)
            .rotationEffect(.degrees(Double(dragOffset.width / 15)))
            .scaleEffect(isDragging ? 0.98 : 1.0)
            .gesture(dragGesture)
            .onTapGesture {
                if let asset = currentAsset { previewItem = PreviewItem(asset: asset) }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: dragOffset)
        }
    }

    private var playOverlay: some View {
        Image(systemName: "play.circle.fill")
            .font(.system(size: 64))
            .foregroundStyle(.white, .black.opacity(0.35))
            .shadow(radius: 6)
    }

    private var cloudDownloadOverlay: some View {
        VStack(spacing: 8) {
            ProgressView()
            Text("MonthDetailView_DownloadingLabel")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func swipeLabel(text: LocalizedStringKey, color: Color, show: Bool) -> some View {
        Text(text)
            .font(.title2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(color.opacity(0.9), in: RoundedRectangle(cornerRadius: 12))
            .rotationEffect(.degrees(color == .red ? 12 : -12))
            .padding(24)
            .opacity(show ? 1 : 0)
            .animation(.easeInOut(duration: 0.15), value: show)
    }

    private var actionButtons: some View {
        HStack(spacing: 28) {
            circleButton(system: "trash.fill", colors: [.red, .orange]) { zap() }

            Button(action: undoLastAction) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.title3.bold())
                    .foregroundColor(.orange)
                    .frame(width: 48, height: 48)
                    .background(Color(.secondarySystemBackground), in: Circle())
            }
            .opacity(currentIndex > 0 ? 1 : 0.3)
            .disabled(currentIndex == 0)

            circleButton(system: "heart.fill", colors: [.green, .mint]) { keep() }
        }
    }

    private func circleButton(system: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.title.bold())
                .foregroundColor(.white)
                .frame(width: 64, height: 64)
                .background(
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: Circle()
                )
                .shadow(color: colors.first!.opacity(0.4), radius: 6, y: 3)
        }
        .disabled(isLoading)
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                isDragging = true
                dragOffset = value.translation
                // Light tap when crossing the action threshold.
                let crossed = abs(value.translation.width) > 100
                if crossed != didCrossThreshold {
                    didCrossThreshold = crossed
                    if crossed { Haptics.light() }
                }
            }
            .onEnded { value in
                isDragging = false
                didCrossThreshold = false
                if value.translation.width < -100 {
                    swipeOut(to: -1000) { zap() }
                } else if value.translation.width > 100 {
                    swipeOut(to: 1000) { keep() }
                } else {
                    withAnimation(.spring()) { dragOffset = .zero }
                }
            }
    }

    private func swipeOut(to x: CGFloat, then action: @escaping () -> Void) {
        withAnimation(.easeOut(duration: 0.25)) {
            dragOffset = CGSize(width: x, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            dragOffset = .zero
            action()
        }
    }

    // MARK: - Summary view

    private var summaryView: some View {
        VStack(spacing: 24) {
            Image(systemName: zappedPhotos.isEmpty ? "checkmark.circle.fill" : "trash.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(zappedPhotos.isEmpty ? .green : .red)

            if zappedPhotos.isEmpty {
                Text("MonthDetailView_NothingToZapLabel")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
            } else {
                Text(String(format: NSLocalizedString("MonthDetailView_ZappedPhotosMessage", comment: ""), zappedPhotos.count))
                    .font(.title2.bold())
                    .foregroundColor(.red)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(zappedPhotos, id: \.localIdentifier) { asset in
                            AssetThumbnailView(asset: asset, size: 72, cornerRadius: 12)
                        }
                    }
                    .padding(.horizontal)
                }

                Button(action: performDeletion) {
                    Group {
                        if isDeleting {
                            ProgressView().tint(.white)
                        } else {
                            Label("MonthDetailView_ZappeActionLabel", systemImage: "trash.fill")
                                .font(.headline)
                        }
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(colors: [.red, .orange], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
                .disabled(isDeleting)
                .padding(.horizontal)
            }

            Button {
                dismiss()
            } label: {
                Text("MonthDetailView_ButtonBackLabel")
                    .font(.body.weight(.medium))
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.1), radius: 16, y: 8)
        )
        .padding()
    }

    // MARK: - Deletion result

    private func deletionResultView(freedBytes: Int64) -> some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.green, .mint], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 96, height: 96)
                Image(systemName: "sparkles")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
            }
            .shadow(color: .green.opacity(0.35), radius: 12, y: 6)

            Text("MonthDetailView_FreedSpaceTitle")
                .font(.title2.bold())

            Text(freedBytesText(freedBytes))
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(
                    LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing)
                )
                .contentTransition(.numericText())

            Text("MonthDetailView_FreedSpaceSubtitle")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button {
                onCompleted?()
                dismiss()
            } label: {
                Text("MonthDetailView_DoneButton")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
            }
            .padding(.top, 8)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.1), radius: 16, y: 8)
        )
        .padding()
    }

    private func freedBytesText(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        return formatter.string(fromByteCount: max(bytes, 0))
    }

    // MARK: - Actions

    private func zap() {
        guard let asset = currentAsset else { return }
        Haptics.rigid()
        zappedPhotos.append(asset)
        persistProgress()
        showNextImage()
    }

    private func keep() {
        guard let asset = currentAsset else { return }
        Haptics.medium()
        keepPhotos.append(asset)
        persistProgress()
        showNextImage()
    }

    private func undoLastAction() {
        guard currentIndex > 0 else { return }
        Haptics.medium()
        currentIndex -= 1
        let asset = assets[currentIndex]
        if zappedPhotos.last == asset {
            zappedPhotos.removeLast()
        } else if keepPhotos.last == asset {
            keepPhotos.removeLast()
        }
        persistProgress()
        loadCurrentImage()
    }

    // MARK: - Data

    private func loadAssets() {
        isLoading = true
        let section = self.section
        let library = self.library
        let saved = progressStore.entry(for: section.id)
        Task {
            let fetched = library.fetchAssets(for: section)
            await MainActor.run {
                self.assets = fetched
                self.isLoading = false

                if fetched.isEmpty {
                    // Nothing to sort: mark complete.
                    self.progressStore.clear(for: section.id)
                    self.onCompleted?()
                    self.dismiss()
                    return
                }

                // Restore a previous session if any.
                if let saved, !saved.isEmpty {
                    let zapSet = Set(saved.zapped)
                    let keepSet = Set(saved.kept)
                    self.zappedPhotos = fetched.filter { zapSet.contains($0.localIdentifier) }
                    self.keepPhotos = fetched.filter { keepSet.contains($0.localIdentifier) }
                    self.currentIndex = min(self.zappedPhotos.count + self.keepPhotos.count, fetched.count)
                } else {
                    self.currentIndex = 0
                }

                self.loadCurrentImage()
            }
        }
    }

    private func persistProgress() {
        let value = MonthProgress(
            zapped: zappedPhotos.map { $0.localIdentifier },
            kept: keepPhotos.map { $0.localIdentifier }
        )
        progressStore.save(value, for: section.id)
    }

    private func loadCurrentImage() {
        if let imageRequestID { PHImageManager.default().cancelImageRequest(imageRequestID) }

        guard currentIndex < assets.count else {
            currentImage = nil
            return
        }

        currentImage = nil
        isDownloadingFromCloud = false
        loadFailed = false
        let asset = assets[currentIndex]
        let manager = PHImageManager.default()

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true // photos & videos from iCloud too
        options.deliveryMode = .opportunistic
        options.isSynchronous = false
        options.progressHandler = { _, _, _, _ in
            DispatchQueue.main.async { self.isDownloadingFromCloud = true }
        }

        let scale = UIScreen.main.scale
        let target = CGSize(width: 700 * scale, height: 700 * scale)
        imageRequestID = manager.requestImage(for: asset, targetSize: target, contentMode: .aspectFit, options: options) { image, info in
            DispatchQueue.main.async {
                self.isDownloadingFromCloud = false
                if let image {
                    self.currentImage = image
                    self.loadFailed = false
                } else {
                    // Only treat the FINAL result (not a degraded placeholder) as a failure,
                    // and never auto-skip: show a placeholder so the user still reviews the item.
                    let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                    if !isDegraded {
                        self.loadFailed = true
                    }
                }
            }
        }
    }

    private func showNextImage() {
        currentIndex += 1
        if currentIndex < assets.count {
            loadCurrentImage()
        } else {
            currentImage = nil
            // Reached the end. If nothing was zapped, complete immediately.
            if zappedPhotos.isEmpty {
                progressStore.clear(for: section.id)
                onCompleted?()
                dismiss()
            }
        }
    }

    private func performDeletion() {
        guard !zappedPhotos.isEmpty else { return }
        isDeleting = true
        let toDelete = zappedPhotos
        let bytes = library.totalSize(of: toDelete)
        Task {
            let success = await library.delete(toDelete)
            await MainActor.run {
                self.isDeleting = false
                if success {
                    Haptics.notify(.success)
                    self.zappedPhotos.removeAll()
                    self.progressStore.clear(for: self.section.id)
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        self.freedBytes = bytes
                    }
                } else {
                    Haptics.notify(.error)
                }
            }
        }
    }
}

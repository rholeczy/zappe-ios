//
//  AssetThumbnailView.swift
//  Zappe
//
//  A reusable thumbnail for a `PHAsset` (photo or video).
//  Loads from the device or iCloud and shows a small video badge.
//

import SwiftUI
import Photos

struct AssetThumbnailView: View {
    let asset: PHAsset
    var size: CGFloat = 40
    var cornerRadius: CGFloat = 8
    /// When true the view fills its parent instead of using a fixed frame.
    var fills: Bool = false

    @State private var thumbnail: UIImage? = nil
    @State private var requestID: PHImageRequestID?

    private var isVideo: Bool { asset.mediaType == .video }

    var body: some View {
        content
            .onAppear(perform: loadThumbnail)
            .onDisappear {
                if let requestID { PHImageManager.default().cancelImageRequest(requestID) }
            }
    }

    @ViewBuilder
    private var content: some View {
        if fills {
            imageLayer
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            imageLayer
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    private var imageLayer: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(.secondarySystemBackground))
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    ProgressView()
                        .scaleEffect(0.6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isVideo {
                    Image(systemName: "video.fill")
                        .font(.system(size: max(9, size * 0.22)))
                        .foregroundColor(.white)
                        .padding(3)
                        .background(.black.opacity(0.55), in: Circle())
                        .padding(3)
                }
            }
            .clipped()
    }

    private func loadThumbnail() {
        guard thumbnail == nil else { return }
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .opportunistic
        options.isNetworkAccessAllowed = true // allow iCloud
        options.resizeMode = .fast

        let scale = UIScreen.main.scale
        let target = CGSize(width: size * scale, height: size * scale)
        requestID = manager.requestImage(for: asset, targetSize: target, contentMode: .aspectFill, options: options) { image, _ in
            if let image { self.thumbnail = image }
        }
    }
}

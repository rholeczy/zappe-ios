//
//  FullScreenMediaView.swift
//  Zappe
//
//  Full-screen preview of a photo or video. Videos are streamed with
//  AVKit and downloaded from iCloud on demand.
//

import SwiftUI
import Photos
import AVKit

struct FullScreenMediaView: View {
    let asset: PHAsset
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer?
    @State private var image: UIImage?
    @State private var isPreparing = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if asset.mediaType == .video {
                if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea()
                        .onAppear { player.play() }
                } else {
                    loadingView
                }
            } else {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .ignoresSafeArea()
                } else {
                    loadingView
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                player?.pause()
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.white, .black.opacity(0.4))
                    .padding()
            }
        }
        .onAppear(perform: prepare)
        .onDisappear { player?.pause() }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(.white)
            Text("MonthDetailView_DownloadingLabel")
                .foregroundColor(.white.opacity(0.8))
                .font(.subheadline)
        }
    }

    private func prepare() {
        let manager = PHImageManager.default()
        if asset.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .automatic
            manager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                DispatchQueue.main.async {
                    if let item { self.player = AVPlayer(playerItem: item) }
                    self.isPreparing = false
                }
            }
        } else {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            options.isSynchronous = false
            let scale = UIScreen.main.scale
            let target = CGSize(width: 1200 * scale, height: 1200 * scale)
            manager.requestImage(for: asset, targetSize: target, contentMode: .aspectFit, options: options) { img, _ in
                DispatchQueue.main.async {
                    if let img { self.image = img }
                    self.isPreparing = false
                }
            }
        }
    }
}

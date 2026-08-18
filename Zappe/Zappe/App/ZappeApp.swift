//
//  ZappeApp.swift
//  Zappe
//
//  Created by Romain Holeczy on 02/07/2025.
//

import SwiftUI

@main
struct ZappeApp: App {
    @State private var isLoading = true
    @StateObject private var library = PhotoLibraryService()
    @StateObject private var progressStore = ProgressStore()
    @AppStorage("appTheme") private var appTheme: AppTheme = .system

    var body: some Scene {
        WindowGroup {
            Group {
                if isLoading {
                    LoadingView()
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                isLoading = false
                            }
                        }
                } else {
                    ContentView()
                        .environmentObject(library)
                        .environmentObject(progressStore)
                }
            }
            .preferredColorScheme(appTheme.colorScheme)
        }
    }
}

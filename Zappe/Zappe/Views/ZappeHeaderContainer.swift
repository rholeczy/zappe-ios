//
//  ZappeHeaderContainer.swift
//  Zappe
//
//

import SwiftUI

struct ZappeHeaderContainer<Content: View>: View {
    private let zappeTitle = LocalizedStringKey("AppTitle")
    let content: Content

    @AppStorage("appTheme") private var appTheme: AppTheme = .system

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image("zappeIcon")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(zappeTitle)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Spacer()
                themeMenu
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(
                Color(.systemBackground)
                    .opacity(0.95)
                    .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
            )
            content
        }
    }

    private var themeMenu: some View {
        Menu {
            Picker("Theme_Picker", selection: $appTheme) {
                ForEach(AppTheme.allCases) { theme in
                    Label(theme.label, systemImage: theme.icon)
                        .tag(theme)
                }
            }
        } label: {
            Image(systemName: appTheme.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: 38, height: 38)
                .background(Color(.secondarySystemBackground), in: Circle())
        }
    }
}

import SwiftUI
import UIKit
import AVFoundation
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var licenseManager: LicenseManager

    @State private var showSettings = false
    @State private var showCleaner = false
    @State private var showLicenseNotice = false
    @StateObject private var patchStore = PatchProjectStore()

    @State private var patchOperationBusy = false
    @State private var patchMessage = "PRONTO — IMPORTE UM ARQUIVO .3105"
    @State private var selectedTab = 0
    @State private var showSuccessToast = false
    @State private var successToastText = "Ativado com sucesso"
    @State private var showImporter = false
    @State private var activePackageIDs: Set<UUID> = []

    var body: some View {
        ZStack {
            AnimatedHyperBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Group {
                    if selectedTab == 0 {
                        homeTab
                    } else {
                        profileTab
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomTabBar
            }

            if showLicenseNotice {
                licenseNoticeOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(20)
            }

            if showSuccessToast {
                VStack {
                    Spacer()
                    successToast
                        .padding(.horizontal, 22)
                        .padding(.bottom, 92)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showCleaner) {
            CleanerView()
        }
        .sheet(item: $patchStore.passwordRequest, onDismiss: patchStore.cancelUnlock) { _ in
            // PatchUnlockPrompt(store: patchStore)
        }
        .sheet(isPresented: $showImporter) {
            FileDocumentPicker(
                allowedContentTypes: [
                    UTType(filenameExtension: "3105") ?? .data,
                    .data
                ],
                copiesSelectedDocument: true,
                allowsMultipleSelection: false,
                onSelection: { result in
                    showImporter = false
                    if case .success(let urls) = result, let url = urls.first {
                        patchStore.importPackage(at: url)
                        patchMessage = "ARQUIVO IMPORTADO — \(url.lastPathComponent)"
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            syncActiveStates()
                        }
                    }
                },
                onCancel: {
                    showImporter = false
                }
            )
            .ignoresSafeArea()
        }
        .onAppear {
            syncActiveStates()
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active, !patchOperationBusy else { return }
            syncActiveStates()
            patchMessage = "PRONTO — IMPORTE UM ARQUIVO .3105"
        }
        .onChange(of: patchStore.items.count) { _ in
            syncActiveStates()
        }
    }

    // MARK: - Principal

    private var homeTab: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("EXTERNAL ROLYPROXY")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 2)

                Text("Importe qualquer arquivo .3105 para aplicar.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.48))

                // Big + button to import
                Button {
                    showImporter = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(AppTheme.accent)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("ADICIONAR AGORA")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Toque para importar qualquer .3105")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.45))
                        }

                        Spacer()

                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.black.opacity(0.48))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(AppTheme.accent.opacity(0.45), lineWidth: 1.5)
                            )
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)

                if !patchStore.items.isEmpty {
                    packagesListSection
                }

                operationStatus
                usageWarning
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 100)
        }
    }

    private var emptyPackagesView: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.white.opacity(0.25))
            Text("Nenhum arquivo importado")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
            Text("Use o botão acima para adicionar um arquivo .3105 real.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.35))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.28))
        )
    }

    private var packagesListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("ARQUIVOS IMPORTADOS", icon: "folder.fill")

            ForEach(patchStore.items) { item in
                packageRow(item)
            }
        }
    }

    private func packageRow(_ item: PatchLibraryItem) -> some View {
        let isActive = activePackageIDs.contains(item.id)
        return HStack(spacing: 13) {
            Image(systemName: isActive ? "checkmark.circle.fill" : "doc.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(isActive ? .green : AppTheme.accent)
                .frame(width: 40, height: 40)
                .background(
                    (isActive ? Color.green : AppTheme.accent).opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(item.project?.name ?? item.packageURL.deletingPathExtension().lastPathComponent)
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(item.packageURL.lastPathComponent)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.40))
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 10) {
                // Apply button
                Button {
                    togglePackage(item, enable: true)
                } label: {
                    Text("Aplicar")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.15), in: Capsule())
                }
                .disabled(patchOperationBusy || isActive)

                // Restore button (green circle)
                Button {
                    togglePackage(item, enable: false)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.green, in: Circle())
                }
                .disabled(patchOperationBusy || !isActive)

                // Delete button
                Button {
                    patchStore.remove(item)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.red.opacity(0.8), in: Circle())
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 68)
        .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isActive ? Color.green.opacity(0.35) : Color.white.opacity(0.07), lineWidth: 1)
        )
    }

    // MARK: - Perfil

    private var profileTab: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Perfil")
                    .font(.system(size: 25, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.top, 2)

                Button {
                    if let url = URL(string: "https://t.me/rolyproxy") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Telegram criador")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Toque para abrir o canal")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.45))
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.black.opacity(0.48))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 100)
        }
    }

    private var profileInfoCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            profileRow(
                title: "KEY DO USUARIO",
                value: maskedLicenseKey(licenseManager.licenseKey),
                icon: "key.fill",
                monospaced: true
            )

            Divider()
                .overlay(Color.white.opacity(0.08))
                .padding(.vertical, 13)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                profileRow(
                    title: "TEMPO RESTANTE",
                    value: remainingTime(until: licenseManager.expirationDate, now: context.date),
                    icon: "timer",
                    monospaced: false
                )
            }

            Divider()
                .overlay(Color.white.opacity(0.08))
                .padding(.vertical, 13)

            profileRow(
                title: "USUARIO",
                value: licenseManager.isActive ? "ATIVO" : "INATIVO",
                icon: "person.fill",
                valueColor: licenseManager.isActive ? .green : .red
            )
        }
        .padding(18)
        .background(Color.black.opacity(0.52), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppTheme.accent.opacity(0.34), lineWidth: 1)
        )
    }

    private func profileRow(
        title: String,
        value: String,
        icon: String,
        monospaced: Bool = false,
        valueColor: Color = .white
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 34, height: 34)
                .background(AppTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.42))

                Text(value)
                    .font(.system(
                        size: 13,
                        weight: .bold,
                        design: monospaced ? .monospaced : .rounded
                    ))
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)
        }
    }

    private var developerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Rectangle()
                    .fill(AppTheme.accent)
                    .frame(width: 3, height: 18)

                Text("INFORMAÇÕES DESENVOLVEDOR")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white)
            }
            .padding(.bottom, 3)

            developerLink(
                title: "CANAL DO YOUTUBE",
                subtitle: "youtube.com/@souzaiosoficial",
                icon: "play.rectangle.fill",
                url: "https://www.youtube.com/@souzaiosoficial"
            )

            developerLink(
                title: "TODA MINHA COMUNIDADE",
                subtitle: "slat.cc/souzaiosoficial",
                icon: "arrow.up.right",
                url: "https://slat.cc/souzaiosoficial"
            )

            developerLink(
                title: "MINHA LOJA OFICIAL",
                subtitle: "souzaiosoficial.lovable.app",
                icon: "cart.fill",
                url: "https://souzaiosoficial.lovable.app/"
            )
        }
    }

    private func developerLink(title: String, subtitle: String, icon: String, url: String) -> some View {
        Button {
            guard let destination = URL(string: url) else { return }
            UIApplication.shared.open(destination)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(AppTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                Text(title)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.30))
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(Color.black.opacity(0.48), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var operationStatus: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(patchOperationBusy ? AppTheme.accent : (!activePackageIDs.isEmpty ? .green : Color.white.opacity(0.20)))
                .frame(width: 7, height: 7)

            Text(patchOperationBusy ? "PROCESSANDO…" : patchMessage)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.56))
                .lineLimit(2)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.30), in: Capsule())
    }

    private var bottomTabBar: some View {
        HStack(spacing: 0) {
            tabButton(icon: "plus.circle.fill", title: "Home", index: 0)
            tabButton(icon: "person.fill", title: "Perfil", index: 1)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.08, green: 0.08, blue: 0.09).opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }

    private func tabButton(icon: String, title: String, index: Int) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedTab = index
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))

                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
            }
            .foregroundStyle(selectedTab == index ? AppTheme.accent : .white.opacity(0.40))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - License notice

    private var licenseNoticeOverlay: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 11) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.green)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("ACESSO LIBERADO")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)

                        Text("Sua KEY está ativa neste dispositivo")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.44))
                    }

                    Spacer()
                }

                noticeRow(
                    title: "KEY",
                    value: licenseManager.licenseKey ?? "Não disponível",
                    icon: "key.fill",
                    monospaced: true
                )

                noticeRow(
                    title: "VENCE EM",
                    value: licenseManager.formattedExpiration,
                    icon: "calendar.badge.clock"
                )

                Button {
                    withAnimation(.easeOut(duration: 0.22)) {
                        showLicenseNotice = false
                    }
                } label: {
                    Text("FECHAR")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .frame(maxWidth: 360)
            .background(
                Color(red: 0.045, green: 0.006, blue: 0.008)
                    .opacity(0.98),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(AppTheme.accent.opacity(0.42), lineWidth: 1)
            )
            .shadow(color: AppTheme.accent.opacity(0.16), radius: 28, y: 12)
        }
    }

    private func noticeRow(
        title: String,
        value: String,
        icon: String,
        monospaced: Bool = false
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 32, height: 32)
                .background(AppTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.38))

                Text(value)
                    .font(.system(
                        size: 12,
                        weight: .bold,
                        design: monospaced ? .monospaced : .rounded
                    ))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()
        }
        .padding(11)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var successToast: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.green)

            Text(successToastText)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(.white)

            Spacer()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.black.opacity(0.90), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(Color.green.opacity(0.30), lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private func maskedLicenseKey(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "Não disponível" }
        let visibleCount = min(4, key.count)
        let visible = String(key.prefix(visibleCount))
        let hidden = String(repeating: "x", count: max(0, key.count - visibleCount))
        return visible + hidden
    }

    private func remainingTime(until expiration: Date?, now: Date) -> String {
        guard let expiration else { return "—" }
        let seconds = max(0, Int(expiration.timeIntervalSince(now)))
        if seconds <= 0 { return "EXPIRADA" }

        let days = seconds / 86_400
        let hours = seconds / 3_600
        let minutes = seconds / 60

        // Mostra só a unidade principal (ex.: key de 1 dia → "23h", key de 7 dias → "6d")
        if days >= 2 {
            return "\(days)d"
        }
        if hours >= 1 {
            return "\(hours)h"
        }
        if minutes >= 1 {
            return "\(minutes)m"
        }
        return "\(seconds)s"
    }


    // MARK: - Patch logic (generalizado para qualquer .3105)

    private func syncActiveStates() {
        var active: Set<UUID> = []
        for item in patchStore.items {
            if DevicePatchService.latestReceipt(projectID: item.id) != nil {
                active.insert(item.id)
            }
        }
        activePackageIDs = active
    }

    private enum PatchActionResult {
        case applied
        case restored
        case unavailable(String)
    }

    private func togglePackage(_ item: PatchLibraryItem, enable: Bool) {
        guard !patchOperationBusy else { return }

        let wasEnabled = activePackageIDs.contains(item.id)
        if wasEnabled == enable { return }

        patchOperationBusy = true
        let name = item.packageURL.lastPathComponent
        patchMessage = "PROCESSANDO — \(name)"

        let project = item.project
        let projectID = item.id

        DispatchQueue.global(qos: .userInitiated).async {
            let result: PatchActionResult

            do {
                if wasEnabled {
                    guard let receipt = DevicePatchService.latestReceipt(projectID: projectID) else {
                        DispatchQueue.main.async {
                            self.activePackageIDs.remove(projectID)
                            self.patchMessage = "NENHUM PATCH ATIVO ENCONTRADO"
                            self.patchOperationBusy = false
                        }
                        return
                    }
                    try DevicePatchService.restore(receipt: receipt)
                    result = .restored
                } else {
                    guard let project else {
                        DispatchQueue.main.async {
                            self.patchStore.requestUnlock(for: item)
                            self.patchMessage = "SENHA NECESSÁRIA — DIGITE A SENHA DO PACOTE"
                            self.patchOperationBusy = false
                        }
                        return
                    }
                    _ = try DevicePatchService.apply(project: project)
                    result = .applied
                }
            } catch {
                if let patchError = error as? PatchPackageError,
                   case .targetAppUnavailable(let bundleID) = patchError {
                    result = .unavailable("APP ALVO NAO ENCONTRADO — \(bundleID). Verifique se o jogo esta instalado e se o acesso ao sandbox esta ativo.")
                } else {
                    result = .unavailable("FALHOU — \(String(describing: error))")
                }
            }

            let ownID = Bundle.main.bundleIdentifier ?? "com.apple.mobile.MobileHouseArrest"
            // bring app back if needed (same as original)
            DispatchQueue.main.async {
                switch result {
                case .applied:
                    self.activePackageIDs.insert(projectID)
                    self.patchMessage = "APLICADO — \(name)"
                    self.successToastText = "Ativado com sucesso"
                    withAnimation { self.showSuccessToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                        withAnimation { self.showSuccessToast = false }
                    }
                case .restored:
                    self.activePackageIDs.remove(projectID)
                    self.patchMessage = "RESTAURADO — \(name)"
                    self.successToastText = "Restaurado com sucesso"
                    withAnimation { self.showSuccessToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                        withAnimation { self.showSuccessToast = false }
                    }
                case .unavailable(let msg):
                    self.patchMessage = msg
                }
                self.patchOperationBusy = false
                self.syncActiveStates()
            }
        }
    }

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AppTheme.accent)
            Text(title)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
        }
        .padding(.top, 6)
    }

    private var usageWarning: some View {
        Text("Use apenas arquivos .3105 de fontes confiáveis. O EXTERNAL aplica o conteúdo do pacote no app alvo.")
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.32))
            .padding(.top, 4)
    }
}

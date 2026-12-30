import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Brand Header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AppTheme.heroGradient)
                        .frame(width: 38, height: 38)
                        .shadow(color: Color(red: 0.8, green: 0.26, blue: 0.88).opacity(0.45), radius: 8, y: 3)

                    Image(systemName: "sparkles")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("LimpiaMac")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text(DiskInfoService.macOSVersionLabel())
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(AppTheme.mutedText)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 32)
            .padding(.bottom, 14)

            // Primary Navigation (scrollable so compact windows never clip bottom action bars)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 3) {
                    sidebarRow(section: .smartCare, badgeText: smartCareBadge)

                    Text("LIMPIEZA")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundColor(Color.white.opacity(0.42))
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, 3)

                    sidebarRow(section: .caches, badgeText: badge(for: .caches))
                    sidebarRow(section: .logsAndJunk, badgeText: badge(for: .logsAndJunk))
                    sidebarRow(section: .trash, badgeText: badge(for: .trash))
                    sidebarRow(section: .developer, badgeText: badge(for: .developer))

                    Text("HERRAMIENTAS")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundColor(Color.white.opacity(0.42))
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, 3)

                    sidebarRow(section: .uninstaller, badgeText: viewModel.appsScannedOnce ? "\(viewModel.installedApps.count)" : nil)
                    sidebarRow(section: .orphanedLeftovers, badgeText: viewModel.orphanedScannedOnce && viewModel.orphanedTotalBytes > 0 ? ByteFormat.string(from: viewModel.orphanedTotalBytes) : nil)
                    sidebarRow(section: .largeFiles, badgeText: viewModel.largeFilesScannedOnce && !viewModel.largeFiles.isEmpty ? "\(viewModel.largeFiles.count)" : nil)
                    sidebarRow(section: .duplicates, badgeText: viewModel.duplicatesScannedOnce && !viewModel.duplicateGroups.isEmpty ? "\(viewModel.duplicateGroups.count)" : nil)
                    sidebarRow(section: .performance, badgeText: viewModel.launchAgentsLoadedOnce && viewModel.enabledLaunchAgentsCount > 0 ? "\(viewModel.enabledLaunchAgentsCount)" : nil)

                    Text("SISTEMA")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundColor(Color.white.opacity(0.42))
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, 3)

                    sidebarRow(section: .settings, badgeText: viewModel.availableUpdate != nil ? "Nueva" : nil)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
            .frame(maxHeight: .infinity)

            // Disk Usage Footer Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 12))
                        .foregroundColor(Color(red: 0.40, green: 0.78, blue: 0.99))
                    Text("Disco principal")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.9))
                    Spacer()
                    Text("\(Int((viewModel.diskSnapshot.usedFraction * 100).rounded()))%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.75))
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 6)
                        Capsule()
                            .fill(AppTheme.heroGradient)
                            .frame(width: max(8, geo.size.width * viewModel.diskSnapshot.usedFraction), height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("Libre: \(ByteFormat.string(from: viewModel.diskSnapshot.freeBytes))")
                        .font(.system(size: 10.5))
                        .foregroundColor(AppTheme.mutedText)
                    Spacer()
                    Text(ByteFormat.string(from: viewModel.diskSnapshot.totalBytes))
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.white.opacity(0.45))
                }
            }
            .glassCard(cornerRadius: 14, padding: 12)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
        .background(AppTheme.sidebarBackground)
    }

    private var smartCareBadge: String? {
        guard viewModel.phase == .results, viewModel.totalSelectedBytes > 0 else { return nil }
        return ByteFormat.string(from: viewModel.totalSelectedBytes)
    }

    private func badge(for category: CleaningCategory) -> String? {
        guard viewModel.phase == .results || viewModel.phase == .completed else { return nil }
        let bytes = viewModel.foundBytes(for: category)
        guard bytes > 0 else { return nil }
        return ByteFormat.string(from: bytes)
    }

    @ViewBuilder
    private func sidebarRow(section: SidebarSection, badgeText: String?) -> some View {
        let isSelected = viewModel.selectedSection == section

        Button {
            viewModel.selectedSection = section
        } label: {
            HStack(spacing: 8) {
                Image(systemName: section.iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(isSelected ? .white : iconColor(for: section))
                    .frame(width: 20)

                Text(section.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.78))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badgeText = badgeText {
                    Text(badgeText)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(isSelected ? 0.95 : 0.80))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.white.opacity(0.22) : Color.white.opacity(0.10))
                        )
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(AppTheme.heroGradient) : AnyShapeStyle(Color.clear))
                    .opacity(isSelected ? 0.88 : 1.0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func iconColor(for section: SidebarSection) -> Color {
        switch section {
        case .smartCare: return Color(red: 0.96, green: 0.36, blue: 0.72)
        case .caches: return Color(red: 0.94, green: 0.36, blue: 0.66)
        case .logsAndJunk: return Color(red: 0.34, green: 0.72, blue: 0.98)
        case .trash: return Color(red: 0.98, green: 0.56, blue: 0.32)
        case .developer: return Color(red: 0.24, green: 0.84, blue: 0.72)
        case .uninstaller: return Color(red: 0.64, green: 0.44, blue: 0.98)
        case .orphanedLeftovers: return Color(red: 0.98, green: 0.42, blue: 0.42)
        case .largeFiles: return Color(red: 0.98, green: 0.64, blue: 0.24)
        case .performance: return Color(red: 0.24, green: 0.72, blue: 0.98)
        case .duplicates: return Color(red: 0.86, green: 0.38, blue: 0.96)
        case .settings: return Color.white.opacity(0.65)
        }
    }
}

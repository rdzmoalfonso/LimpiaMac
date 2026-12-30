import SwiftUI

struct SmartCareView: View {
    @EnvironmentObject private var viewModel: AppViewModel
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 0) {
            if !viewModel.hasFullDiskAccess {
                fullDiskAccessBanner
                    .padding(.horizontal, 36)
                    .padding(.top, 26)
            }

            if viewModel.phase == .idle && viewModel.settings.shouldShowWeeklyReminder {
                weeklyReminderBanner
                    .padding(.horizontal, 36)
                    .padding(.top, 12)
            }

            Spacer(minLength: 16)

            switch viewModel.phase {
            case .idle:
                idleContent
            case .scanning:
                scanningContent
            case .results:
                resultsContent
            case .cleaning:
                cleaningContent
            case .completed:
                completedContent
            }

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    // MARK: - Banner

    private var weeklyReminderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 16))
                .foregroundColor(Color(red: 0.24, green: 0.72, blue: 0.98))

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.settings.scheduleFrequency == .disabled
                     ? "Recordatorio de limpieza semanal"
                     : viewModel.settings.scheduleFrequency.reminderLabel)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                Text(viewModel.settings.daysSinceLastCleanup.map { "Han pasado \($0) días desde tu última limpieza." } ?? "Es buen momento para tu primera limpieza programada.")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.mutedText)
            }

            Spacer()

            Button("Analizar ahora") {
                viewModel.startScan()
            }
            .buttonStyle(SecondaryGlassButtonStyle())

            Button("Ahora no") {
                viewModel.dismissWeeklyReminder()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(AppTheme.mutedText)
        }
        .glassCard(cornerRadius: 12, padding: 12)
    }

    private var fullDiskAccessBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 16))
                .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.28))

            VStack(alignment: .leading, spacing: 2) {
                Text("Permiso recomendado: Acceso total al disco")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)
                Text("Necesario para analizar y vaciar la Papelera y algunas cachés protegidas de macOS.")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.mutedText)
            }

            Spacer()

            Button("Abrir Ajustes") {
                DiskInfoService.openFullDiskAccessSettings()
            }
            .buttonStyle(SecondaryGlassButtonStyle())
        }
        .glassCard(cornerRadius: 14, padding: 12)
    }

    // MARK: - Idle

    private var idleContent: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(AppTheme.heroGradient)
                    .frame(width: 170, height: 170)
                    .blur(radius: 36)
                    .opacity(pulse ? 0.55 : 0.30)
                    .scaleEffect(pulse ? 1.08 : 0.94)

                Circle()
                    .strokeBorder(AppTheme.heroGradient, lineWidth: 3)
                    .frame(width: 148, height: 148)
                    .opacity(0.65)

                Circle()
                    .fill(AppTheme.subtleSurface)
                    .frame(width: 132, height: 132)
                    .overlay(
                        Image(systemName: "sparkles")
                            .font(.system(size: 54, weight: .medium))
                            .foregroundStyle(AppTheme.heroGradient)
                    )
            }

            VStack(spacing: 8) {
                Text("Cuidado Inteligente")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)

                Text("Analiza cachés, registros, descargas incompletas, Papelera y restos de desarrollador en un solo clic.")
                    .font(.system(size: 14.5))
                    .foregroundColor(AppTheme.mutedText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }

            Button {
                viewModel.startScan()
            } label: {
                Label("Analizar Mac", systemImage: "magnifyingglass")
            }
            .buttonStyle(PrimaryGlowButtonStyle())

            // Mini category chips
            HStack(spacing: 12) {
                ForEach(CleaningCategory.allCases) { category in
                    HStack(spacing: 6) {
                        Image(systemName: category.iconName)
                            .font(.system(size: 11.5))
                            .foregroundStyle(
                                LinearGradient(colors: category.accentColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                        Text(category.title.components(separatedBy: " ").first ?? category.title)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(AppTheme.mutedText)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(AppTheme.subtleSurface))
                }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 36)
    }

    // MARK: - Scanning

    private var scanningContent: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 10)
                    .frame(width: 168, height: 168)

                Circle()
                    .trim(from: 0, to: max(0.08, viewModel.scanProgress))
                    .stroke(
                        AppTheme.heroGradient,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 168, height: 168)
                    .animation(.easeOut(duration: 0.35), value: viewModel.scanProgress)

                VStack(spacing: 4) {
                    Text("\(Int((viewModel.scanProgress * 100).rounded()))%")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Analizando")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(AppTheme.mutedText)
                }
            }

            VStack(spacing: 6) {
                Text("Buscando archivos innecesarios...")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)

                Text(viewModel.scanStatusMessage)
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
            }

            // Category pills progress
            HStack(spacing: 12) {
                ForEach(CleaningCategory.allCases) { cat in
                    let done = viewModel.completedCategories.contains(cat)
                    HStack(spacing: 6) {
                        Image(systemName: done ? "checkmark.circle.fill" : cat.iconName)
                            .foregroundColor(done ? Color(red: 0.22, green: 0.88, blue: 0.62) : .white.opacity(0.5))
                        Text(cat.rawValue == "logsAndJunk" ? "Registros" : cat.title.components(separatedBy: " ").first ?? cat.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(done ? 0.95 : 0.55))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(done ? Color(red: 0.16, green: 0.82, blue: 0.58).opacity(0.18) : Color.white.opacity(0.06))
                    )
                }
            }
        }
        .padding(.horizontal, 36)
    }

    // MARK: - Results

    private var resultsContent: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text(viewModel.totalSelectedBytes > 0 ? "Listo para liberar" : "Tu Mac está muy limpio")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(AppTheme.mutedText)

                Text(ByteFormat.string(from: viewModel.totalSelectedBytes))
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppTheme.heroGradient)

                Text("\(viewModel.totalSelectedCount) elementos seleccionados de \(viewModel.items.count) encontrados")
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.mutedText)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                ForEach(CleaningCategory.allCases) { category in
                    categorySummaryCard(category)
                }
            }
            .frame(maxWidth: 740)

            HStack(spacing: 14) {
                Button {
                    viewModel.startScan()
                } label: {
                    Label("Volver a analizar", systemImage: "arrow.clockwise")
                }
                .buttonStyle(SecondaryGlassButtonStyle())

                Button {
                    viewModel.requestCleanAll()
                } label: {
                    Label(
                        viewModel.totalSelectedBytes > 0
                            ? "Limpiar \(ByteFormat.string(from: viewModel.totalSelectedBytes))"
                            : "Nada seleccionado",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(PrimaryGlowButtonStyle(isDisabled: viewModel.totalSelectedCount == 0))
                .disabled(viewModel.totalSelectedCount == 0)
            }
            .padding(.top, 4)

            Text(viewModel.settings.deleteMode == .moveToTrash
                 ? "Modo seguro activo: los archivos se moverán a la Papelera (excepto los que ya están en ella)."
                 : "Atención: el modo de eliminación permanente está activo en Ajustes.")
                .font(.system(size: 11.5))
                .foregroundColor(viewModel.settings.deleteMode == .moveToTrash
                                 ? AppTheme.mutedText
                                 : Color(red: 1.0, green: 0.72, blue: 0.30))
        }
        .padding(.horizontal, 36)
    }

    private func categorySummaryCard(_ category: CleaningCategory) -> some View {
        let total = viewModel.foundBytes(for: category)
        let selected = viewModel.selectedBytes(for: category)
        let count = viewModel.items(for: category).count

        return Button {
            switch category {
            case .caches: viewModel.selectedSection = .caches
            case .logsAndJunk: viewModel.selectedSection = .logsAndJunk
            case .trash: viewModel.selectedSection = .trash
            case .developer: viewModel.selectedSection = .developer
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: category.accentColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 44, height: 44)
                    Image(systemName: category.iconName)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(category.title)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                        .lineLimit(1)

                    if count == 0 {
                        Text("Limpio · Sin elementos")
                            .font(.system(size: 11.5))
                            .foregroundColor(Color(red: 0.25, green: 0.88, blue: 0.64))
                    } else {
                        Text("\(count) elementos · \(ByteFormat.string(from: selected)) marcados")
                            .font(.system(size: 11.5))
                            .foregroundColor(AppTheme.mutedText)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(ByteFormat.string(from: total))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)
                    Text("Revisar ›")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(AppTheme.mutedText)
                }
            }
            .glassCard(cornerRadius: 16, padding: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Cleaning

    private var cleaningContent: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 10)
                    .frame(width: 160, height: 160)

                Circle()
                    .trim(from: 0, to: max(0.05, viewModel.cleanProgress))
                    .stroke(
                        AppTheme.successGradient,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 160, height: 160)
                    .animation(.easeOut(duration: 0.25), value: viewModel.cleanProgress)

                Image(systemName: "wand.and.stars")
                    .font(.system(size: 42))
                    .foregroundStyle(AppTheme.successGradient)
            }

            VStack(spacing: 6) {
                Text("Limpiando tu Mac...")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.primaryText)

                Text(viewModel.cleanStatusMessage)
                    .font(.system(size: 13))
                    .foregroundColor(AppTheme.mutedText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 36)
    }

    // MARK: - Completed

    private var completedContent: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(AppTheme.successGradient)
                    .frame(width: 132, height: 132)
                    .blur(radius: 30)
                    .opacity(0.45)

                Circle()
                    .fill(AppTheme.successGradient)
                    .frame(width: 96, height: 96)
                    .overlay(
                        Image(systemName: "checkmark")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundColor(AppTheme.primaryText)
                    )
            }

            if let summary = viewModel.lastSummary {
                VStack(spacing: 6) {
                    Text("¡Limpieza completada!")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.primaryText)

                    Text("Se procesaron \(ByteFormat.string(from: summary.freedBytes)) en \(summary.cleanedItemsCount) elementos")
                        .font(.system(size: 15))
                        .foregroundColor(AppTheme.mutedText)
                }

                HStack(spacing: 16) {
                    statPill(title: "Espacio libre actual", value: ByteFormat.string(from: summary.freeSpaceAfterBytes))
                    if summary.movedToTrashCount > 0 {
                        statPill(title: "A la Papelera", value: "\(summary.movedToTrashCount) elem.")
                    }
                    if summary.permanentlyDeletedCount > 0 {
                        statPill(title: "Eliminados", value: "\(summary.permanentlyDeletedCount) elem.")
                    }
                }

                if !summary.failedItems.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(summary.failedItems.count) elementos no se pudieron limpiar (pueden estar en uso):")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Color(red: 1.0, green: 0.76, blue: 0.32))
                        ForEach(summary.failedItems.prefix(4), id: \.self) { msg in
                            Text("• \(msg)")
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.mutedText)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: 520, alignment: .leading)
                    .glassCard(cornerRadius: 12, padding: 12)
                }
            }

            HStack(spacing: 12) {
                if !viewModel.items.isEmpty {
                    Button("Ver elementos restantes") {
                        viewModel.phase = .results
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                }

                Button {
                    viewModel.startScan()
                } label: {
                    Label("Nuevo análisis", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryGlowButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 36)
    }

    private func statPill(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(AppTheme.mutedText)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(AppTheme.primaryText)
        }
        .glassCard(cornerRadius: 14, padding: 14)
    }
}

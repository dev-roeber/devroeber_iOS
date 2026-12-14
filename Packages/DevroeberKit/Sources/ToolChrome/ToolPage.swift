import SwiftUI
import Core
import ToolKit
import DesignSystem

/// Zustand, den eine Tool-Seite statt des Dashboard-Zustands zeigt (z. B. „GPU-PC aus“).
public struct ToolPageStatus: Equatable {
    public var level: StatusLevel
    public var text: String

    public init(_ level: StatusLevel, _ text: String) {
        self.level = level
        self.text = text
    }
}

/// Einheitlicher Rahmen jeder Tool-Seite (Design Abschnitt 5):
/// Bauteil und Port, Titel mit Kurzangaben, Status-Pille, echter Signalweg mit Zonenband,
/// dann der Inhalt, die Telemetrie (24 h) und unten die Glas-Aktionsleiste.
public struct ToolPage<Content: View, Actions: View>: View {
    let descriptor: ToolDescriptor
    let context: ToolContext
    let taglines: [String]
    let status: ToolPageStatus?
    let telemetryNote: String?
    let content: Content
    let actions: Actions
    let compactControls: Bool
    @State private var control: ToolControlModel
    @State private var showInfo = false
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// - Parameters:
    ///   - taglines: Kurzangaben unter dem Titel, z. B. „Foto/Video“, „8-MiB-Chunks“.
    ///   - status: eigener Zustand; ohne Angabe gilt `/api/tools/health`.
    ///   - telemetryNote: Zusatz rechts in der Telemetrie-Kopfzeile, z. B. „2 Jobs“.
    public init(descriptor: ToolDescriptor, context: ToolContext, taglines: [String] = [],
                status: ToolPageStatus? = nil, telemetryNote: String? = nil,
                compactControls: Bool = false,
                @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.descriptor = descriptor
        self.context = context
        self.taglines = taglines
        self.status = status
        self.telemetryNote = telemetryNote
        self.content = content()
        self.actions = actions()
        self.compactControls = compactControls
        _control = State(initialValue: ToolControlModel(api: context.api, descriptor: descriptor))
    }

    public var body: some View {
        Group {
            if verticalSizeClass == .compact {
                landscape
            } else {
                portrait
            }
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle(descriptor.title)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if compactControls { Section { actions } }
                    Button("Signalweg und Zonen", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
                        showInfo = true
                    }
                    if control.canControl {
                        Section("Dienst steuern") {
                            ForEach(ToolAction.allCases, id: \.self) { action in
                                Button(action.label, systemImage: action.symbol, role: action == .stop ? .destructive : nil) {
                                    Task { await control.perform(action) }
                                }
                            }
                        }
                    }
                } label: {
                    Label("Mehr", systemImage: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showInfo) { ToolInfoSheet(descriptor: descriptor) }
        .safeAreaInset(edge: .bottom) {
            if !compactControls { ToolActionBar { actions } }
        }
        .task { await control.refresh() }
        .task(id: isDown) {
            // Zustand 1.5: bei gestörtem Dienst alle 15 s neu prüfen.
            while isDown, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await control.refresh()
            }
        }
    }

    /// Hochformat: alles untereinander.
    private var portrait: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: tokens.spacing.l) {
                head
                signalPath
                notices
                content
                telemetry
            }
            .padding(.horizontal, tokens.spacing.page)
            .padding(.bottom, tokens.spacing.xxl)
        }
    }

    /// Querformat (Design 8.7/8.8): links Kopf, Signalweg und Telemetrie, rechts der Inhalt; beide Spalten scrollen
    /// für sich. 58 pt Rand für Dynamic Island und Rundung.
    private var landscape: some View {
        HStack(alignment: .top, spacing: tokens.spacing.l) {
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    head
                    signalPath
                    telemetry
                }
                .padding(.bottom, tokens.spacing.xxl)
            }
            .frame(width: 300)
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    notices
                    content
                }
                .padding(.bottom, tokens.spacing.xxl)
            }
        }
        .padding(.horizontal, tokens.spacing.pageLandscape)
    }

    private var head: some View {
        ToolPageHead(descriptor: descriptor, taglines: taglines, status: resolvedStatus)
    }

    @ViewBuilder
    private var signalPath: some View {
        if !compactControls, let path = descriptor.wiring?.path {
            SurfaceCard(padding: tokens.spacing.m) {
                SignalPathView(hops: path, active: resolvedStatus.level == .online)
            }
        }
    }

    @ViewBuilder
    private var notices: some View {
        if control.loadedOnce && descriptor.adminOnly && !control.isAdmin {
            AdminOnlyCard(descriptor: descriptor)
        } else if let health = control.health, health.level == .offline, !health.isStopped {
            ServiceDownCard(descriptor: descriptor, health: health) {
                Task { await control.refresh() }
            }
        }
    }

    private var telemetry: some View {
        TelemetryCard(store: context.telemetry, name: descriptor.healthName, note: telemetryNote)
    }

    private var isDown: Bool {
        guard let health = control.health else { return false }
        return health.level == .offline && !health.isStopped
    }

    private var resolvedStatus: ToolPageStatus {
        if let status { return status }
        guard control.loadedOnce else { return ToolPageStatus(.unknown, "prüft …") }
        guard let health = control.health else { return ToolPageStatus(.unknown, "keine Daten") }
        if health.isStopped { return ToolPageStatus(.unknown, "beendet") }
        let level = StatusLevel(health.level)
        return ToolPageStatus(level, level.label)
    }
}

/// Kopf: Bauteil, Route und Port; Titel mit Kurzangaben; Status-Pille.
struct ToolPageHead: View {
    let descriptor: ToolDescriptor
    let taglines: [String]
    let status: ToolPageStatus
    @Environment(\.designTokens) private var tokens

    var body: some View {
        VStack(alignment: .leading, spacing: tokens.spacing.s) {
            HStack(spacing: tokens.spacing.s) {
                PartTag(descriptor.part)
                Text(descriptor.wiring?.route ?? descriptor.displayAddress)
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: tokens.spacing.s) {
                Text(descriptor.title)
                    .font(tokens.typography.pageTitle)
                    .tracking(-0.8)
                    .foregroundStyle(tokens.palette.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: tokens.spacing.s)
                StatusPill(status.level, text: status.text)
            }
            let tags = taglines + (descriptor.adminOnly ? ["nur Admin"] : [])
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: tokens.spacing.xs) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(tokens.typography.meta)
                                .foregroundStyle(tag == "nur Admin" ? tokens.palette.gold : tokens.palette.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .overlay(
                                    RoundedRectangle(cornerRadius: tokens.radius.chip, style: .continuous)
                                        .strokeBorder(tokens.palette.surfaceLine, lineWidth: 0.5)
                                )
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Telemetrie · 24 h: lokal gemessene Antwortzeiten je 30-min-Feld (der Server führt keinen Verlauf).
public struct TelemetryCard: View {
    let snapshot: () -> TelemetrySeries
    let note: String?
    @Environment(\.designTokens) private var tokens

    public init(series: TelemetrySeries, note: String? = nil) {
        self.snapshot = { series }
        self.note = note
    }

    init(store: TelemetryStore, name: String, note: String?) {
        self.snapshot = { store.series(for: name) }
        self.note = note
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let series = snapshot()
            let now = context.date
            let measured = series.measuredSlots(now: now)
            SurfaceCard(padding: tokens.spacing.m) {
                VStack(alignment: .leading, spacing: tokens.spacing.s) {
                    HStack {
                        Kicker("Telemetrie · 24 h")
                        Spacer()
                        Text(([series.p95(now: now).map { "p95 \(Int($0.rounded())) ms" } ?? "p95 —"] + (note.map { [$0] } ?? []))
                            .joined(separator: " · "))
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textSecondary)
                    }
                    HeatmapStrip(values: series.heat(now: now))
                    HStack {
                        ForEach(axisLabels(now: now), id: \.self) { label in
                            Text(label)
                            if label != "jetzt" { Spacer() }
                        }
                    }
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
                    TelemetryDetails(series: series, now: now)
                    if measured == 0 {
                        Text("keine Daten · die App misst selbst, solange sie geöffnet ist")
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textMuted)
                    }
                }
            }
        }
    }

    /// Uhrzeiten vor 24, 18, 12 und 6 Stunden, dann „jetzt“.
    private func axisLabels(now: Date) -> [String] {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH"
        return [24, 18, 12, 6].map { formatter.string(from: now.addingTimeInterval(-Double($0) * 3600)) } + ["jetzt"]
    }
}

/// Glas-Aktionsleiste am unteren Rand. Genau eine Hauptaktion je Seite (`.glassProminent`).
public struct ToolActionBar<Content: View>: View {
    let content: Content
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        GlassEffectContainer(spacing: tokens.spacing.s) {
            HStack(spacing: tokens.spacing.s) {
                content
            }
            .controlSize(.large)
        }
        .padding(.horizontal, verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page)
        .padding(.bottom, tokens.spacing.s)
    }
}

/// Knopf in der Aktionsleiste: Glas, Hauptaktion mit `.glassProminent` in Cyan, destruktiv in Koralle.
public struct ToolActionButton: View {
    public enum Kind { case secondary, primary, destructive }

    let title: String
    let symbol: String
    let kind: Kind
    let action: () -> Void
    @Environment(\.designTokens) private var tokens

    public init(_ title: String, systemImage: String, kind: Kind = .secondary, action: @escaping () -> Void) {
        self.title = title
        self.symbol = systemImage
        self.kind = kind
        self.action = action
    }

    public var body: some View {
        switch kind {
        case .primary:
            Button(action: action) {
                Label(title, systemImage: symbol).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(tokens.palette.cyan)
            .foregroundStyle(tokens.palette.onPrimary)
        case .secondary:
            Button(action: action) {
                Label(title, systemImage: symbol).labelStyle(.titleOnly).lineLimit(1)
            }
            .buttonStyle(.glass)
            .accessibilityLabel(title)
        case .destructive:
            Button(role: .destructive, action: action) {
                Label(title, systemImage: symbol).labelStyle(.titleOnly).lineLimit(1)
            }
            .buttonStyle(.glass)
            .tint(tokens.palette.coral)
            .accessibilityLabel(title)
        }
    }
}

/// Zustand 1.5 „Dienst gestört“: Das Dashboard meldet den Dienst als nicht erreichbar.
struct ServiceDownCard: View {
    let descriptor: ToolDescriptor
    let health: ToolHealth
    let retry: () -> Void
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker(health.httpStatus.map { "\($0) · gestört" } ?? "gestört", color: tokens.palette.coral)
                Text("Dienst antwortet nicht")
                    .font(tokens.typography.cardTitle)
                    .foregroundStyle(tokens.palette.text)
                Text("Das Dashboard erreicht \(descriptor.title) auf \(descriptor.wiring?.port ?? "seinem Port") nicht. Was du in der App vorbereitet hast, bleibt erhalten. Die App prüft alle 15 s neu.")
                    .font(tokens.typography.caption)
                    .foregroundStyle(tokens.palette.textSecondary)
                if let detail = health.detail, !detail.isEmpty {
                    Text(detail).font(tokens.typography.meta).foregroundStyle(tokens.palette.textMuted)
                }
                Button("Erneut versuchen", systemImage: "arrow.clockwise", action: retry)
                    .buttonStyle(.glass)
            }
        }
    }
}

/// Zustand 1.6 „Kein Zugriff (nur Admin)“.
struct AdminOnlyCard: View {
    let descriptor: ToolDescriptor
    @Environment(\.designTokens) private var tokens

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: tokens.spacing.s) {
                Kicker("403 · nur Admin", color: tokens.palette.coral)
                Text("Nur für Admins")
                    .font(tokens.typography.cardTitle)
                    .foregroundStyle(tokens.palette.text)
                Text("\(descriptor.title) prüft die Admin-Rolle. Dein Konto ist angemeldet, hat sie aber nicht. Admin-Rechte vergibt ein Admin über das Dashboard.")
                    .font(tokens.typography.caption)
                    .foregroundStyle(tokens.palette.textSecondary)
            }
        }
    }
}

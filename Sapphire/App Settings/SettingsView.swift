//
//  SettingsView.swift
//  Sapphire
//
//  Created by Shariq Charolia on 2025-07-10.
//

import SwiftUI

struct SettingsView: View {
    private let settings: SettingsModel
    @State private var editingSession: SettingsEditingSession
    @State private var selectedSection: SettingsSection? = .general
    @State private var showAccountPane = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(settings: SettingsModel = .shared) {
        self.settings = settings
        self._editingSession = State(initialValue: SettingsEditingSession(model: settings))
    }

    var body: some View {
        ZStack {
            PeakMidnightBackdrop()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HStack(spacing: 4) {
                SettingsSidebarView(
                    selectedSection: $selectedSection,
                    showAccountPane: $showAccountPane,
                    onQuit: {
                        editingSession.flushPendingSave()
                        NSApp.terminate(nil)
                    }
                )
                    .frame(width: 230)
                    .background(PeakMidnightSurface(radius: 22, material: true))
                    .padding(.leading, 12)
                    .padding(.vertical, 12)

                ZStack(alignment: .topLeading) {
                    SettingsDetailView(selectedSection: selectedSection ?? .general)
                        .id(selectedSection ?? .general)
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .opacity.combined(with: .offset(x: 0, y: 7)),
                            removal: .opacity))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 30)
                .padding(.trailing, 8)
                .clipped()
                .animation(reduceMotion ? nil : PeakMidnightMotion.page, value: selectedSection)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(editingSession)
        .environment(\.peakMidnightSettings, true)
        .tint(PeakMidnightPalette.glacier)
        .background(PeakMidnightPalette.canvas)
        .clipShape(RoundedRectangle(cornerRadius: NotchConfiguration.settingsWindowCornerRadius, style: .continuous))
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .sapphireOpenAccountPane)) { _ in
            showAccountPane = false
            selectedSection = .about
        }
        .onReceive(NotificationCenter.default.publisher(for: .sapphireSettingsWillClose)) { _ in
            editingSession.flushPendingSave()
            SystemAppFetcher.shared.releaseCachedApps()
            AppIconLoader.releaseCache()
        }
        .onDisappear {
            editingSession.flushPendingSave()
            SystemAppFetcher.shared.releaseCachedApps()
            AppIconLoader.releaseCache()
        }
    }
}

// Settings-only translation of the Orbit Midnight 1.0 optical grammar.
// Keeping these primitives in the existing settings target avoids altering
// project membership, notch materials, or shared HUD styling.
private struct PeakMidnightSettingsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var peakMidnightSettings: Bool {
        get { self[PeakMidnightSettingsKey.self] }
        set { self[PeakMidnightSettingsKey.self] = newValue }
    }
}

enum PeakMidnightPalette {
    static let canvas = Color(red: 12/255, green: 16/255, blue: 27/255)
    static let structure = Color(red: 16/255, green: 24/255, blue: 38/255)
    static let panel = Color(red: 23/255, green: 33/255, blue: 49/255)
    static let glass = Color(red: 35/255, green: 53/255, blue: 77/255)
    static let glacier = Color(red: 167/255, green: 201/255, blue: 246/255)
}

enum PeakMidnightMotion {
    static let hover = Animation.easeOut(duration: 0.16)
    static let press = Animation.easeOut(duration: 0.10)
    static let page = Animation.timingCurve(0.22, 0.72, 0.24, 1, duration: 0.26)
    static let selection = Animation.spring(response: 0.29, dampingFraction: 0.88)
}

struct PeakMidnightBackdrop: View {
    var body: some View {
        ZStack {
            PeakMidnightPalette.canvas
            RadialGradient(colors: [PeakMidnightPalette.glacier.opacity(0.18), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 540)
            RadialGradient(colors: [Color(red: 0.22, green: 0.27, blue: 0.51).opacity(0.24), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 480)
        }
    }
}

struct PeakMidnightSurface: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let radius: CGFloat
    var material = false
    var selected = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if material && !reduceTransparency {
                shape.fill(.regularMaterial)
                shape.fill(PeakMidnightPalette.structure.opacity(0.60))
            } else {
                shape.fill(material ? PeakMidnightPalette.structure : PeakMidnightPalette.panel)
            }
            shape.fill(PeakMidnightPalette.glacier.opacity(selected ? 0.21 : material ? 0.10 : 0.035))
            if material || selected {
                shape.fill(RadialGradient(colors: [.white.opacity(0.095), .clear],
                                          center: .topLeading, startRadius: 0, endRadius: 220))
                shape.inset(by: 1).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.07)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: PeakMidnightPalette.glacier.opacity(selected ? 0.88 : 0.27), location: 0),
                .init(color: PeakMidnightPalette.glacier.opacity(0.12), location: 0.46),
                .init(color: PeakMidnightPalette.glacier.opacity(0.06), location: 0.70),
                .init(color: PeakMidnightPalette.glacier.opacity(selected ? 0.38 : 0.19), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
        .shadow(color: .black.opacity(material ? 0.20 : 0), radius: material ? 9 : 0, x: 0, y: 4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct PeakMidnightHover: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    let radius: CGFloat
    var pressed = false
    var prominent = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(hovered && enabled ? (prominent ? 0.17 : 0.09) : 0),
                                                   PeakMidnightPalette.glacier.opacity(hovered && enabled ? 0.035 : 0)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(PeakMidnightPalette.glacier.opacity(hovered && enabled ? (prominent ? 0.75 : 0.46) : 0), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
            .opacity(pressed && enabled ? 0.86 : 1)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : PeakMidnightMotion.hover, value: hovered)
            .animation(reduceMotion ? nil : PeakMidnightMotion.press, value: pressed)
    }
}

struct PeakMidnightButtonStyle: ButtonStyle {
    var radius: CGFloat = 12
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PeakMidnightHover(radius: radius, pressed: configuration.isPressed, prominent: prominent))
    }
}

struct PeakMidnightHero: View {
    let openAppearance: () -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                heroCopy
                Spacer(minLength: 8)
                PeakMidnightNotchArt()
                    .frame(width: 166, height: 94)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 14) {
                heroCopy
                PeakMidnightNotchArt()
                    .frame(height: 94)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PeakMidnightSurface(radius: 25, material: true))
    }

    private var heroCopy: some View {
            VStack(alignment: .leading, spacing: 7) {
                Text("ORBIT MIDNIGHT")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(PeakMidnightPalette.glacier)
                Text("Orbit Peak").font(.system(size: 26, weight: .semibold))
                Text("Notch").font(.system(size: 13)).foregroundStyle(.secondary)
                Button(action: openAppearance) {
                    Label("Appearance", systemImage: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PeakMidnightPalette.structure)
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .background(PeakMidnightPalette.glacier, in: Capsule())
                }
                .buttonStyle(PeakMidnightButtonStyle(radius: 20, prominent: true))
            }
    }
}

// Static optical illustration in settings only: not a live notch preview.
private struct PeakMidnightNotchArt: View {
    var body: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [PeakMidnightPalette.glacier.opacity(0.26), .clear],
                                     center: .center, startRadius: 0, endRadius: 88))
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.96, blue: 1),
                                                      Color(red: 0.48, green: 0.60, blue: 0.76),
                                                      PeakMidnightPalette.structure,
                                                      Color(red: 0.60, green: 0.73, blue: 0.88)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 7)
                        .fill(LinearGradient(colors: [PeakMidnightPalette.glass, PeakMidnightPalette.canvas],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(3)
                    RoundedRectangle(cornerRadius: 7)
                        .fill(RadialGradient(colors: [.white.opacity(0.18), .clear],
                                             center: .topLeading, startRadius: 0, endRadius: 100))
                        .padding(3)
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(.white.opacity(0.30), lineWidth: 1).padding(3)
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.30), .clear, .black.opacity(0.20)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                        .padding(5)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.black)
                        .frame(width: 55, height: 12)
                        .padding(.top, 3)
                    HStack(spacing: 8) {
                        Image(systemName: "waveform")
                            .font(.system(size: 13, weight: .medium))
                        VStack(alignment: .leading, spacing: 4) {
                            Capsule().fill(PeakMidnightPalette.glacier.opacity(0.75)).frame(width: 32, height: 3)
                            Capsule().fill(PeakMidnightPalette.glacier.opacity(0.28)).frame(width: 19, height: 3)
                        }
                    }
                    .foregroundStyle(PeakMidnightPalette.glacier)
                    .padding(8)
                    .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 9))
                    .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(PeakMidnightPalette.glacier.opacity(0.38), lineWidth: 1) }
                    .padding(.top, 24)
                }
                .frame(width: 144, height: 72)
                Capsule().fill(LinearGradient(colors: [PeakMidnightPalette.glacier, PeakMidnightPalette.structure],
                                             startPoint: .top, endPoint: .bottom))
                    .frame(width: 161, height: 5)
            }
            .shadow(color: .black.opacity(0.32), radius: 5, x: 0, y: 5)
        }
    }
}


// Existing section labels and descriptions remain the localization source.
struct PeakMidnightPageHeading: View {
    @Environment(\.peakMidnightSettings) private var midnight
    let section: SettingsSection
    let title: LocalizedStringKey
    var body: some View {
        if midnight {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 30, weight: .semibold))
                Text(verbatim: section.shortDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(title).font(.largeTitle.bold()).padding(.bottom)
        }
    }
}

struct PeakMidnightModuleHero: View {
    let section: SettingsSection
    var body: some View {
        HStack(spacing: 18) {
            PeakMidnightModuleIcon(symbol: section.systemImage, size: 58)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: section.label).font(.system(size: 22, weight: .semibold))
                Text(verbatim: section.shortDescription)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PeakMidnightSurface(radius: 24, material: true))
    }
}

struct PeakMidnightModuleIcon: View {
    let symbol: String
    let size: CGFloat
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(LinearGradient(colors: [PeakMidnightPalette.glacier, PeakMidnightPalette.glacier.opacity(0.72)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .background(PeakMidnightSurface(radius: size * 0.29, selected: size >= 34))
            .accessibilityHidden(true)
    }
}

struct PeakMidnightQuickLinks: View {
    private let destinations: [SettingsSection] = [.widgets, .music, .calendar, .notes, .battery, .apps]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10, alignment: .topLeading)], spacing: 10) {
            ForEach(destinations) { section in
                Button { SettingsNavigation.open(section) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            PeakMidnightModuleIcon(symbol: section.systemImage, size: 34)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(verbatim: section.label).font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: section.shortDescription)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
                    .padding(13)
                    .background(PeakMidnightSurface(radius: 15))
                }
                .buttonStyle(PeakMidnightButtonStyle(radius: 15))
                .help(section.shortDescription)
            }
        }
    }
}


// Common explicit action style for settings, not for notch or background HUD.
struct PeakMidnightActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(prominent && enabled ? PeakMidnightPalette.structure : Color.primary)
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background {
                if prominent && enabled {
                    Capsule().fill(PeakMidnightPalette.glacier)
                } else {
                    PeakMidnightSurface(radius: 18)
                }
            }
            .opacity(enabled ? 1 : 0.5)
            .modifier(PeakMidnightHover(radius: 18, pressed: configuration.isPressed, prominent: prominent))
    }
}

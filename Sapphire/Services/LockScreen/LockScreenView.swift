//
//  LockScreenView.swift
//  Sapphire
//
//  Created by Shariq Charolia on 2025-09-11.
//

import SwiftUI
import EventKit
import AppKit

// MARK: - Lock Screen Navigation
enum LockScreenMusicView: Hashable {
    case player
    case queueAndPlaylists
    case playlistDetail(SpotifyPlaylist)
    case devices
    case lyrics
    case loginPrompt
}

class LockScreenNavigationManager: ObservableObject {
    @Published var viewStack: [LockScreenMusicView] = [.player]

    var currentView: LockScreenMusicView {
        viewStack.last ?? .player
    }

    func navigateTo(_ view: LockScreenMusicView) {
        viewStack.append(view)
    }

    func goBack() {
        if viewStack.count > 1 {
            _ = viewStack.popLast()
        }
    }
}

private struct LockScreenBackButton: View {
    @EnvironmentObject var navigationManager: LockScreenNavigationManager

    var body: some View {
        Button(action: {
            navigationManager.goBack()
        }) {
            Image(systemName: "chevron.backward")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .padding(10)
                .background(Color.white.opacity(0.15).clipShape(Circle()))
        }
        .buttonStyle(.plain)
        .padding()
    }
}

// MARK: - Environment Keys
private struct LockScreenWidgetHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private extension EnvironmentValues {
    var lockScreenWidgetHeight: CGFloat? {
        get { self[LockScreenWidgetHeightKey.self] }
        set { self[LockScreenWidgetHeightKey.self] = newValue }
    }
}

struct LockScreenMiniWidgetHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var lockScreenMiniWidgetHeight: CGFloat? {
        get { self[LockScreenMiniWidgetHeightKey.self] }
        set { self[LockScreenMiniWidgetHeightKey.self] = newValue }
    }
}

// MARK: - Main View Container
struct LockScreenMainWidgetContainerView: View {
    @ObservedSettings var settings: SettingsObserver
    @StateObject private var navigationManager = LockScreenNavigationManager()
    @State private var maxMainWidgetHeight: CGFloat = 0
    @State private var dummyStack: [NotchWidgetMode] = []
    @State private var playerStack: [NotchWidgetMode] = [.musicPlayer]

    var body: some View {
        HStack(alignment: .top, spacing: LockScreenConfiguration.widgetSpacing) {
            ForEach(settings.settings.lockScreenMainWidgets, id: \.self) { widgetType in
                widgetView(for: widgetType)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: navigationManager.currentView)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: maxMainWidgetHeight)
        .fixedSize(horizontal: true, vertical: false)
        .onPreferenceChange(SizePreferenceKey.self) { sizes in
            let maxHeight = sizes.map(\.height).max() ?? 0
            if maxMainWidgetHeight != maxHeight {
                maxMainWidgetHeight = maxHeight
            }
        }
        .environment(\.lockScreenWidgetHeight, nil)
        .environmentObject(navigationManager)
    }

    @ViewBuilder
    private func widgetView(for widgetType: LockScreenMainWidgetType) -> some View {
        let fadeTransition = AnyTransition.opacity.animation(.easeInOut(duration: 0.2))

        switch widgetType {
        case .music:
            LockScreenConditionalMusicView(
                showWhenPaused: settings.settings.lockScreenShowMusicWhenPaused
            ) {
                PeakCompactLockMusicView()
            }
            .transition(fadeTransition)
        case .weather:
            LockScreenWeatherView()
                .transition(fadeTransition)
        case .calendar:
            LockScreenCalendarView()
                .transition(fadeTransition)
        case .battery:
            LockScreenBatteryMainView()
                .transition(fadeTransition)
        case .focus:
            LockScreenFocusMainView()
                .transition(fadeTransition)
        case .timer:
            LockScreenTimerMainView()
                .transition(fadeTransition)
        case .notes:
            LockScreenNotesMainView()
                .transition(fadeTransition)
        case .clipboard:
            LockScreenClipboardMainView()
                .transition(fadeTransition)
        }
    }

    private var musicNavigationHostView: some View {
        LockScreenPaddedBackground {
            ZStack(alignment: .topLeading) {
                musicPage(for: navigationManager.currentView)
                    .id(navigationManager.currentView)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))

                if navigationManager.currentView != .player {
                    LockScreenBackButton()
                        .padding(.top, 52)
                        .zIndex(10)
                        .transition(.opacity)
                }
            }
        }
    }

    @ViewBuilder
    private func musicPage(for page: LockScreenMusicView) -> some View {
        switch page {
        case .player:
            MusicPlayerView(navigationStack: $playerStack, isLockScreenMode: true)
        case .queueAndPlaylists, .devices:
            QueueAndPlaylistsView(navigationStack: $dummyStack, isLockScreenMode: true)
        case .playlistDetail(let playlist):
            PlaylistView(playlist: playlist, isLockScreenMode: true)
        case .lyrics:
            LyricsView()
        case .loginPrompt:
            LoginPromptView(navigationStack: $dummyStack)
        }
    }

}

private struct LockScreenConditionalMusicView<Content: View>: View {
    private var musicManager: MusicManager { .shared }

    let showWhenPaused: Bool
    let content: Content

    init(showWhenPaused: Bool, @ViewBuilder content: () -> Content) {
        self.showWhenPaused = showWhenPaused
        self.content = content()
    }

    var body: some View {
        let hasTrack = !(musicManager.title?.isEmpty ?? true)
        if musicManager.isPlaying || (showWhenPaused && hasTrack) {
            content
                .transition(.opacity.animation(.easeInOut(duration: 0.2)))
        }
    }
}

// MARK: - Reusable Background
struct LockScreenPaddedBackground<Content: View>: View {
    @Environment(\.lockScreenWidgetHeight) private var _lockScreenWidgetHeight: CGFloat?
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(LockScreenConfiguration.backgroundPadding)
            .measureSize()
            .frame(minHeight: _lockScreenWidgetHeight, alignment: .top)
            .background(backgroundMaterial)
    }

    @ViewBuilder
    private var backgroundMaterial: some View {
        LockScreenCardSurface()
    }
}

// MARK: - Specific Widget Views
struct LockScreenWeatherView: View {
    @Environment(\.lockScreenWidgetHeight) private var _lockScreenWidgetHeight: CGFloat?

    var body: some View {
        WeatherPlayerView()
            .padding(LockScreenConfiguration.backgroundPadding)
            .measureSize()
            .frame(minHeight: _lockScreenWidgetHeight, alignment: .top)
            .background(
                LockScreenCardSurface()
            )
    }
}

// Compact, read-only lock-screen agenda. Full calendar remains in the notch.
struct LockScreenCalendarView: View {
    @EnvironmentObject private var calendarService: CalendarService
    @AppStorage("OrbitPeak.lockScreenPrivateAgenda") private var privateAgenda = false

    private var nextEvents: [EKEvent] {
        Array(calendarService.upcomingEvents.filter { $0.endDate > Date() }.prefix(2))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Image(systemName: "calendar").foregroundStyle(Color(red: 0.65, green: 0.79, blue: 0.96))
                Text("Agenda").font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                Text(Date(), format: .dateTime.day().month(.abbreviated))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if nextEvents.isEmpty {
                Text("No upcoming events").font(.system(size: 12)).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            ForEach(Array(nextEvents.enumerated()), id: \.offset) { _, event in
                HStack(spacing: 7) {
                    Circle().fill(Color(red: 0.65, green: 0.79, blue: 0.96)).frame(width: 5, height: 5)
                    Text(privateAgenda ? String(localized: "Calendar event") : (event.title ?? "")).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(event.startDate, format: .dateTime.hour().minute())
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if let reminder = calendarService.upcomingReminders.first {
                HStack(spacing: 6) {
                    Image(systemName: "checklist").foregroundStyle(.secondary)
                    Text(privateAgenda ? String(localized: "Reminder") : (reminder.title ?? "")).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 300, height: 116, alignment: .topLeading)
        .foregroundStyle(.white)
        .background(LockScreenCardSurface())
        .onAppear { calendarService.refreshUpcomingAgenda() }
    }
}

private struct PeakCompactLockMusicView: View {
    private var music: MusicManager { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 11) {
                MusicArtworkImage(image: music.artwork, size: 43)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.title ?? String(localized: "Nothing Playing"))
                        .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(music.artist ?? "").font(.system(size: 11))
                        .foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    LockScreenMusicPaneController.shared.open()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Expand music"))
            }
            HStack(spacing: 24) {
                Spacer(minLength: 0)
                Button { Task { await music.previousTrack() } } label: {
                    Image(systemName: "backward.fill")
                }
                Button {
                    Task { if music.isPlaying { await music.pause() } else { await music.play() } }
                } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                }
                Button { Task { await music.nextTrack() } } label: {
                    Image(systemName: "forward.fill")
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 14, weight: .semibold))
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 300, height: 116, alignment: .center)
        .foregroundStyle(.white)
        .background(LockScreenCardSurface())
    }
}

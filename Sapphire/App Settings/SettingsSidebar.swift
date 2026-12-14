//
//  SettingsSidebar.swift
//  Sapphire
//
//  Created by Shariq Charolia on 2025-07-10.
//

import SwiftUI

struct SettingsSidebarGroup: Identifiable {
    let id: String
    let title: String
    let sections: [SettingsSection]
}

extension SettingsSection {
    static let sidebarGroups = sidebarGroups(includingOverview: SettingsAssistant.isSupported)

    static func sidebarGroups(includingOverview: Bool) -> [SettingsSidebarGroup] {
        [
            .init(id: "general", title: String(localized: "General"), sections: [.general]),
            .init(id: "notch", title: String(localized: "Notch"), sections: [.appearance, .widgets, .liveActivities, .appActivities, .fileProgress, .lockScreen, .notifications, .hud]),
            .init(id: "widgetsAndContent", title: String(localized: "Widgets & Content"), sections: [.music, .weather, .calendar, .battery, .audio, .bluetooth, .fileShelf, .notes, .clipboard, .mirror, .caffeine]),
            .init(id: "systemAndUtilities", title: String(localized: "System & Utilities"), sections: [.snapZones, .devActivity, .apps]),
            .init(id: "about", title: "", sections: [.about])
        ]
    }

    static func sidebarGroups(matching searchText: String) -> [SettingsSidebarGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sidebarGroups }

        return sidebarGroups.compactMap { group in
            let matches = group.sections.filter { section in
                let haystacks = [section.label, section.shortDescription] + section.searchTokens + section.localizedSearchKeywords
                let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                return terms.allSatisfy { term in
                    haystacks.contains { $0.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
                }
            }
            return matches.isEmpty ? nil : SettingsSidebarGroup(id: group.id, title: group.title, sections: matches)
        }
    }
}

struct SettingsSidebarView: View {
    @Binding var selectedSection: SettingsSection?
    @Binding var showAccountPane: Bool
    let onQuit: () -> Void
    @ObservedObject private var subscriptionManager = SubscriptionManager.shared
    @State private var searchText = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var navigationSelection

    private var filteredGroups: [SettingsSidebarGroup] {
        SettingsSection.sidebarGroups(matching: searchText)
    }

    private var lockedSections: Set<SettingsSection> {
        Set(SettingsSection.sidebarGroups
            .flatMap(\.sections)
            .filter { section in
                section.requiredPremiumFeature
                    .map { !subscriptionManager.hasAccess(to: $0) } ?? false
            })
    }

    var body: some View {
        let lockedSections = lockedSections
        let filteredGroups = filteredGroups

        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 32)

            HStack(spacing: 11) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "ORBIT")
                        .font(.system(size: 10, weight: .semibold)).tracking(2.4)
                    Text(verbatim: "Peak").font(.system(size: 23, weight: .semibold))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 16)

            ClearableSearchField(placeholder: "Search settings", text: $searchText)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(PeakMidnightSurface(radius: 12))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
                .onSubmit {
                    if let first = filteredGroups.first?.sections.first { navigate(first) }
                }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(filteredGroups) { group in
                            if !group.title.isEmpty {
                                Text(verbatim: group.title.uppercased())
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(1.2)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 9)
                                    .padding(.top, 10)
                                    .padding(.bottom, 3)
                            }
                            ForEach(group.sections) { section in
                                Button { navigate(section) } label: {
                                    SidebarRowView(
                                        section: section,
                                        isPremiumLocked: lockedSections.contains(section),
                                        isSelected: selectedSection == section,
                                        navigationSelection: navigationSelection
                                    )
                                }
                                .buttonStyle(PeakMidnightButtonStyle(radius: 12))
                                .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
                                .help(section.shortDescription)
                                .id(section)
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 10)
                    .animation(reduceMotion ? nil : PeakMidnightMotion.selection, value: selectedSection)
                }
                .scrollIndicators(.hidden)
                .onChange(of: selectedSection) { _, section in
                    if let section, searchText.isEmpty {
                        // Scroll only on deliberate navigation, never on data refresh.
                        withAnimation(reduceMotion ? nil : PeakMidnightMotion.page) {
                            proxy.scrollTo(section, anchor: nil)
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SapphireSelectSection"))) { notification in
                if let sectionName = notification.object as? String,
                   let section = SettingsSection(rawValue: sectionName) {
                    if !filteredGroups.contains(where: { $0.sections.contains(section) }) {
                        searchText = ""
                    }
                    navigate(section)
                }
            }

            if !searchText.isEmpty && filteredGroups.isEmpty {
                Text("No settings matched \"\(searchText)\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }

            Spacer(minLength: 0)

            Button(action: onQuit) {
                HStack {
                    Image(systemName: "power.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.red)
                        .frame(width: 30, height: 30)
                        .background(Color.red.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text("Quit")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                }
                .padding(.vertical, 3)
                .padding(.leading, 12)
            }
            .buttonStyle(PeakMidnightButtonStyle())
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            HStack {
                Circle().fill(PeakMidnightPalette.glacier).frame(width: 5, height: 5)
                Text("Orbit Midnight").font(.system(size: 10, weight: .medium))
                Spacer()
                Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    .font(.system(size: 10, design: .monospaced))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private func navigate(_ section: SettingsSection) {
        guard selectedSection != section else { return }
        selectedSection = section
        showAccountPane = false
    }
}

// MARK: - Sidebar Profile Card
struct SidebarAccountCardView: View {
    @ObservedObject var subscriptionManager: SubscriptionManager
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if subscriptionManager.isSignedIn {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(
                                    colors: subscriptionManager.tierGradientColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                            Text(verbatim: subscriptionManager.userInitials)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white.opacity(0.9))
                        }
                    } else {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 30, weight: .regular))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: subscriptionManager.userDisplayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(verbatim: subscriptionManager.tierLabel)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.3))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? Color.white.opacity(0.06) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}

struct TrafficLightButtonStyle: ButtonStyle {
    let color: Color; let isHovering: Bool
    func makeBody(configuration: Configuration) -> some View {
        ZStack { Circle().fill(color); configuration.label.foregroundStyle(.black.opacity(0.6)).opacity(isHovering ? 1 : 0) }.frame(width: 12, height: 12)
    }
}

fileprivate struct SidebarRowView: View {
    let section: SettingsSection
    let isPremiumLocked: Bool
    let isSelected: Bool
    let navigationSelection: Namespace.ID

    var body: some View {
        HStack(spacing: 9) {
            PeakMidnightModuleIcon(symbol: section.systemImage, size: 27)
            Text(verbatim: section.label)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
            if section.isBeta {
                Text("BETA")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(Color.orange.opacity(0.18), in: Capsule())
            }
            Spacer()
            if isPremiumLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Capsule()
                .fill(PeakMidnightPalette.glacier)
                .frame(width: 3, height: 17)
                .opacity(isSelected ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 7)
        .background {
            if isSelected {
                PeakMidnightSurface(radius: 12, selected: true)
                    .matchedGeometryEffect(id: "peak-navigation", in: navigationSelection)
            }
        }
        .contentShape(Rectangle())
    }
}
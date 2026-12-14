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
                return haystacks.contains { $0.localizedCaseInsensitiveContains(query) }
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

            // MARK: 1. Search Settings (Top of Sidebar)
            ClearableSearchField(placeholder: "Search settings", text: $searchText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(PeakMidnightSurface(radius: 12))
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Orbit Peak").font(.system(size: 17, weight: .semibold))
                    Text("Orbit Midnight")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(PeakMidnightPalette.glacier)
                }
                Spacer()
            }
            .padding(12)

            // MARK: 3. Settings Sections list
            List(selection: Binding(
                get: { selectedSection },
                set: { value in
                    selectedSection = value
                    if value != nil {
                        showAccountPane = false
                    }
                }
            )) {
                ForEach(filteredGroups) { group in
                    Section {
                        ForEach(group.sections) { section in
                            SidebarRowView(
                                section: section,
                                isPremiumLocked: lockedSections.contains(section),
                                isSelected: selectedSection == section
                            )
                            .tag(section)
                            .listRowInsets(EdgeInsets(top: 1, leading: 7, bottom: 1, trailing: 7))
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        Text(verbatim: group.title)
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.sidebar).scrollContentBackground(.hidden)
            .frame(maxHeight: .infinity, alignment: .top)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SapphireSelectSection"))) { notification in
                if let sectionName = notification.object as? String,
                   let section = SettingsSection(rawValue: sectionName) {
                    withAnimation(reduceMotion ? nil : PeakMidnightMotion.page) {
                        self.selectedSection = section
                        self.showAccountPane = false
                    }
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

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(PeakMidnightPalette.glacier)
                .frame(width: 3, height: 17)
                .opacity(isSelected ? 1 : 0)
                .accessibilityHidden(true)
            Image(systemName: section.systemImage)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(PeakMidnightPalette.glacier)
                .frame(width: 27, height: 27)
                .background(PeakMidnightSurface(radius: 8, selected: isSelected))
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
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 5)
        .background {
            if isSelected { PeakMidnightSurface(radius: 12, selected: true) }
        }
        .modifier(PeakMidnightHover(radius: 12))
    }
}
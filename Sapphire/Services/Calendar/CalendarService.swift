//
//  CalendarService.swift
//  Sapphire
//
//  Created by Shariq Charolia on 2025-06-28.
//

import Foundation
import EventKit
import AppKit

class CalendarService: ObservableObject {
    private let eventStore = SharedEventStore.store

    @Published var eventsForSelectedDate: [EKEvent] = []
    @Published var remindersForSelectedDate: [EKReminder] = []

    @Published var upcomingEvents: [EKEvent] = []
    @Published var upcomingReminders: [EKReminder] = []

    private var currentlyTrackedDate: Date = Date()

    private let workQueue = DispatchQueue(label: "com.sapphire.calendarQueue", qos: .userInitiated)
    private var selectedEventsGeneration = 0
    private var upcomingEventsGeneration = 0
    private var selectedRemindersGeneration = 0
    private var upcomingRemindersGeneration = 0
    private var eventStoreRefreshWorkItem: DispatchWorkItem?
    private var boundaryTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(eventStoreChanged),
            name: .EKEventStoreChanged,
            object: eventStore
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(timeContextChanged),
                name: name,
                object: nil
            )
        }
        workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.timeContextChanged()
        })
    }

    deinit {
        eventStoreRefreshWorkItem?.cancel()
        boundaryTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }

    private var hasAnyAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
            || EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    }

    @objc private func timeContextChanged() {
        eventStoreChanged()
    }

    private func scheduleBoundaryRefresh(for events: [EKEvent]) {
        dispatchPrecondition(condition: .onQueue(.main))
        boundaryTimer?.invalidate()
        boundaryTimer = nil
        let now = Date()
        let intervals = events.compactMap { event -> (start: Date, end: Date)? in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return (start, end)
        }
        let reminderIntervals = upcomingReminders.compactMap { reminder -> (start: Date, end: Date)? in
            guard let due = reminder.dueDateComponents?.date, due > now else { return nil }
            return (due, due)
        }
        let boundary = CalendarSchedule.nextRefreshBoundary(now: now, events: intervals + reminderIntervals, startOffsets: [-86400, -1800, -600, 0])
        let delay = max(1, boundary.timeIntervalSince(now) + 1)
        boundaryTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.boundaryTimer = nil
            self.fetchAllUpcomingEvents()
            self.fetchAllUpcomingReminders()
        }
        boundaryTimer?.tolerance = min(5, delay * 0.05)
    }

    func requestAccess() {
        eventStore.requestFullAccessToEvents { [weak self] (_, _) in
            DispatchQueue.main.async {
                self?.refreshUpcomingAgenda()
                self?.requestRemindersAccess()
            }
        }
    }

    private func requestRemindersAccess() {
        eventStore.requestFullAccessToReminders { [weak self] (_, _) in
            DispatchQueue.main.async { self?.refreshUpcomingAgenda() }
        }
    }

    func refreshUpcomingAgenda() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
                self.fetchEvents(for: self.currentlyTrackedDate)
                self.fetchAllUpcomingEvents()
            } else {
                self.selectedEventsGeneration &+= 1
                self.upcomingEventsGeneration &+= 1
                self.eventsForSelectedDate = []
                self.upcomingEvents = []
            }
            if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess {
                self.fetchReminders(for: self.currentlyTrackedDate)
                self.fetchAllUpcomingReminders()
            } else {
                self.selectedRemindersGeneration &+= 1
                self.upcomingRemindersGeneration &+= 1
                self.remindersForSelectedDate = []
                self.upcomingReminders = []
            }
        }
    }

    @objc private func eventStoreChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.hasAnyAccess else { return }
            self.eventStoreRefreshWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.refreshUpcomingAgenda()
            }
            self.eventStoreRefreshWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
        }
    }

    @objc private func applicationDidBecomeActive() {
        refreshUpcomingAgenda()
    }

    private func visibleEventCalendars() -> [EKCalendar] {
        let calendarPreferences = UserDefaults.standard.persistentDomain(
            forName: CalendarVisibilityFilter.calendarPreferencesDomain
        )

        return eventStore.calendars(for: .event).filter {
            CalendarVisibilityFilter.isVisible(
                calendarIdentifier: $0.calendarIdentifier,
                calendarPreferences: calendarPreferences
            )
        }
    }

    func fetchEvents(for date: Date) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.fetchEvents(for: date) }
            return
        }

        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }

        self.currentlyTrackedDate = date
        selectedEventsGeneration &+= 1
        let generation = selectedEventsGeneration

        workQueue.async { [weak self] in
            guard let self = self else { return }

            let calendars = self.visibleEventCalendars()
            let calendar = Calendar.current
            let startDate = calendar.startOfDay(for: date)
            guard let endDate = calendar.date(byAdding: .day, value: 1, to: startDate) else { return }

            let predicate = self.eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: calendars)

            let fetchedEvents = self.eventStore.events(matching: predicate)
                .sorted {
                    if $0.isAllDay && !$1.isAllDay {
                        return true
                    }
                    if !$0.isAllDay && $1.isAllDay {
                        return false
                    }
                    return $0.startDate < $1.startDate
                }

            DispatchQueue.main.async {
                guard self.selectedEventsGeneration == generation else { return }
                self.eventsForSelectedDate = fetchedEvents
            }
        }
    }

    private func fetchAllUpcomingEvents() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.fetchAllUpcomingEvents() }
            return
        }

        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }

        upcomingEventsGeneration &+= 1
        let generation = upcomingEventsGeneration
        workQueue.async { [weak self] in
            guard let self = self else { return }

            let calendars = self.visibleEventCalendars()
            let now = Date()
            guard let twoDaysFromNow = Calendar.current.date(byAdding: .hour, value: 48, to: now) else { return }

            let predicate = self.eventStore.predicateForEvents(withStart: now, end: twoDaysFromNow, calendars: calendars)
            let fetchedEvents = self.eventStore.events(matching: predicate)
                .filter { !$0.isAllDay }
                .sorted { $0.startDate < $1.startDate }

            DispatchQueue.main.async {
                guard self.upcomingEventsGeneration == generation else { return }
                self.upcomingEvents = fetchedEvents
                self.scheduleBoundaryRefresh(for: fetchedEvents)
            }
        }
    }

    func fetchReminders(for date: Date) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.fetchReminders(for: date) }
            return
        }

        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return }

        currentlyTrackedDate = date
        selectedRemindersGeneration &+= 1
        let generation = selectedRemindersGeneration
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: date)
        guard let endDate = calendar.date(byAdding: .day, value: 1, to: startDate) else { return }

        let predicate = eventStore.predicateForIncompleteReminders(withDueDateStarting: startDate, ending: endDate, calendars: nil)

        eventStore.fetchReminders(matching: predicate) { [weak self] reminders in
            guard let self = self else { return }

            self.workQueue.async {
                let sortedReminders = reminders?.sorted(by: {
                    let date1 = $0.dueDateComponents?.date ?? .distantFuture
                    let date2 = $1.dueDateComponents?.date ?? .distantFuture
                    return date1 < date2
                }) ?? []

                DispatchQueue.main.async {
                    guard self.selectedRemindersGeneration == generation else { return }
                    self.remindersForSelectedDate = sortedReminders
                }
            }
        }
    }

    private func fetchAllUpcomingReminders() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.fetchAllUpcomingReminders() }
            return
        }

        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return }

        upcomingRemindersGeneration &+= 1
        let generation = upcomingRemindersGeneration
        let now = Date()
        guard let twoDaysFromNow = Calendar.current.date(byAdding: .hour, value: 48, to: now) else { return }

        let predicate = eventStore.predicateForIncompleteReminders(withDueDateStarting: now, ending: twoDaysFromNow, calendars: nil)

        eventStore.fetchReminders(matching: predicate) { [weak self] reminders in
            guard let self = self else { return }

            self.workQueue.async {
                let sortedReminders = reminders?.sorted(by: {
                    let date1 = $0.dueDateComponents?.date ?? .distantFuture
                    let date2 = $1.dueDateComponents?.date ?? .distantFuture
                    return date1 < date2
                }) ?? []

                DispatchQueue.main.async {
                    guard self.upcomingRemindersGeneration == generation else { return }
                    self.upcomingReminders = sortedReminders
                    self.scheduleBoundaryRefresh(for: self.upcomingEvents)
                }
            }
        }
    }

    enum AgendaError: LocalizedError {
        case permission, emptyTitle, noCalendar, missingReminder, invalidDates
        var errorDescription: String? {
            switch self {
            case .permission: return String(localized: "Allow access in System Settings first.")
            case .emptyTitle: return String(localized: "Enter a title.")
            case .noCalendar: return String(localized: "No writable default calendar or reminder list is available.")
            case .missingReminder: return String(localized: "The reminder is no longer available.")
            case .invalidDates: return String(localized: "The end must be after the start.")
            }
        }
    }

    @MainActor
    func createEvent(title: String, start: Date, end: Date) throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw AgendaError.permission }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw AgendaError.emptyTitle }
        guard end > start else { throw AgendaError.invalidDates }
        guard let calendar = eventStore.defaultCalendarForNewEvents, calendar.allowsContentModifications else { throw AgendaError.noCalendar }
        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.startDate = start
        event.endDate = end
        event.calendar = calendar
        try eventStore.save(event, span: .thisEvent, commit: true)
        refreshUpcomingAgenda()
    }

    @MainActor
    func createReminder(title: String, due: Date) throws {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { throw AgendaError.permission }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw AgendaError.emptyTitle }
        guard let calendar = eventStore.defaultCalendarForNewReminders(), calendar.allowsContentModifications else { throw AgendaError.noCalendar }
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.calendar = calendar
        reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
        try eventStore.save(reminder, commit: true)
        refreshUpcomingAgenda()
    }

    @MainActor
    func completeReminder(id: String) throws {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { throw AgendaError.permission }
        guard let reminder = eventStore.calendarItem(withIdentifier: id) as? EKReminder,
              reminder.calendar.allowsContentModifications else { throw AgendaError.missingReminder }
        reminder.isCompleted = true
        reminder.completionDate = Date()
        try eventStore.save(reminder, commit: true)
        refreshUpcomingAgenda()
    }

}
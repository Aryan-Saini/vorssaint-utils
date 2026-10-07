// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The next timed event, or the one under way, stays readable beside the
/// camera and moves below a physical notch when the menu bar cannot spare
/// two useful wings. Paired with another activity, that activity's mark
/// takes the title's side and the event keeps its dot and clock. A Join
/// control sits with the clock when Settings asks for one and the event
/// carries a Teams, Zoom or Google Meet link. With more than one countdown
/// the dot gives way to a "+1" after the title, or beside the clock when
/// paired; events starting together take turns, and a later one is named by
/// its time beside the clock.
struct NotchCalendarStrip: View {
    @ObservedObject var service: NotchService
    /// Where the island draws it: its own strip as of the last update, or
    /// another display's when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchCalendarJoinButton) private var joinButton = false

    private var geometry: NotchGeometry { displayGeometry ?? service.compactActivityGeometry }
    private var text: NotchCalendarStrings { FeatureStrings.notchCalendar(l10n.language) }
    private var usesFullRow: Bool { geometry.compactActivityUsesFooter || geometry.compactActivityWingWidth == 0 }

    var body: some View {
        // An event ending moves the countdown on, or clears it, before the
        // strip has left.
        NotchStripHold(calendar.stack, shows: service.compactActivity == .calendar) { content($0) }
    }

    @ViewBuilder private func content(_ stack: NotchCalendarStack?) -> some View {
        if let stack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let countdown = stack.shown(at: context.date)
                let displayTitle = Self.displayTitle(countdown.event, untitled: text.untitled)
                let remaining = NotchCalendarSupport.countdownText(until: countdown.target, now: context.date)
                let showsJoin = joinButton && stack.first.event.meetingURL != nil
                Group {
                    if let companion = service.compactCompanion, geometry.compactActivityWingWidth > 0 {
                        paired(stack, countdown, companion: companion, title: displayTitle, remaining: remaining,
                               now: context.date, showsJoin: showsJoin)
                    } else if usesFullRow {
                        soloFullRow(stack, countdown, title: displayTitle, remaining: remaining, now: context.date,
                                    showsJoin: showsJoin)
                    } else {
                        soloWings(stack, countdown, title: displayTitle, remaining: remaining, now: context.date,
                                  showsJoin: showsJoin)
                    }
                }
                .animation(.easeInOut(duration: 0.3), value: countdown.event.id)
                .buttonStyle(.plain)
                .padding(.horizontal, geometry.compactActivityHorizontalPadding)
                .padding(.top, geometry.compactActivityTopPadding)
            }
            .accessibilityIdentifier("notch.calendarCountdown")
        }
    }

    private func countdownAccessibility(_ stack: NotchCalendarStack, _ countdown: NotchCalendarCountdown,
                                        title: String, now: Date, showsJoin: Bool) -> NotchCountdownAccessibility {
        // VoiceOver reads every event at once rather than whichever has its turn.
        let titles = ([countdown] + stack.countdowns.filter { $0 != countdown })
            .map { Self.displayTitle($0.event, untitled: text.untitled) }
        return NotchCountdownAccessibility(label: "\(countdown.ongoing ? text.ongoing : text.next): \(titles.joined(separator: ", "))",
                                    value: NotchCalendarSupport.countdownAccessibilityText(
                                        until: countdown.target, now: now, locale: l10n.language.formattingLocale()),
                                    hint: FeatureStrings.notch(l10n.language).open, help: title,
                                    join: showsJoin ? text.joinMeeting : nil,
                                    onJoin: showsJoin ? { service.joinCountdownMeeting() } : nil)
    }

    private var rowInset: CGFloat { max(10, geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0)) }

    /// One row below the camera: title opens Calendar, Join opens the meeting.
    @ViewBuilder private func soloFullRow(_ stack: NotchCalendarStack, _ countdown: NotchCalendarCountdown,
                                          title: String, remaining: String, now: Date,
                                          showsJoin: Bool) -> some View {
        Group {
            if showsJoin {
                HStack(spacing: 6) {
                    Button { service.openCountdownEvent() } label: {
                        HStack(spacing: 6) {
                            Self.leadingDot(stack, shown: countdown)
                            Self.title(title, id: countdown.event.id)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if stack.others > 0 { Self.badge(stack.others) }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: false))
                    joinControl
                    Button { service.openCountdownEvent() } label: {
                        Self.clock(remaining, ongoing: countdown.ongoing)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: true))
                }
            } else {
                Button { service.openCountdownEvent() } label: {
                    // Center the event and clock together while keeping the whole row clickable.
                    HStack(spacing: 6) {
                        Self.leadingDot(stack, shown: countdown)
                        Self.title(title, id: countdown.event.id)
                        if stack.others > 0 { Self.badge(stack.others) }
                        Self.clock(remaining, ongoing: countdown.ongoing)
                            .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: false))
            }
        }
        .padding(.horizontal, rowInset)
        .frame(width: geometry.compactActivitySize.width - geometry.compactActivityHorizontalPadding * 2,
               height: geometry.compactActivityContentHeight)
    }

    /// Title left of the camera, clock (and Join) on the right as siblings so
    /// neither click steals the other.
    private func soloWings(_ stack: NotchCalendarStack, _ countdown: NotchCalendarCountdown, title: String,
                           remaining: String, now: Date, showsJoin: Bool) -> some View {
        let inset = geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0)
        return HStack(spacing: 0) {
            Button { service.openCountdownEvent() } label: {
                HStack(spacing: NotchCalendarSupport.stripTitleSpacing) {
                    Self.leadingDot(stack, shown: countdown)
                    Self.title(title, id: countdown.event.id)
                    if stack.others > 0 { Self.badge(stack.others) }
                }
                .padding(.leading, inset)
                .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                       alignment: .trailing)
                .clipped()
                .contentShape(Rectangle())
            }
            .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: false))
            Color.clear.frame(width: geometry.compactActivityCameraGap)
            HStack(spacing: NotchCalendarSupport.stripJoinSpacing) {
                if showsJoin { joinControl }
                Button { service.openCountdownEvent() } label: {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: NotchCalendarSupport.stripClockSpacing) {
                            Self.clock(remaining, ongoing: countdown.ongoing)
                            Text(NotchCalendarSupport.stackTimeText(stack, shown: countdown, then: text.then,
                                                                    locale: l10n.language.formattingLocale()))
                                .font(.system(size: 11, weight: .medium)).monospacedDigit()
                                .foregroundStyle(.white.opacity(0.55))
                                .fixedSize()
                        }
                        Self.clock(remaining, ongoing: countdown.ongoing)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: showsJoin))
            }
            .padding(.trailing, inset)
            .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                   alignment: .leading)
        }
        .frame(width: geometry.compactActivitySize.width - geometry.compactActivityHorizontalPadding * 2,
               height: geometry.compactActivityContentHeight)
    }

    /// Both sides sit at the ends, as a timer's pair does, and each opens
    /// its own page. Below a crowded notch the row splits the same way.
    private func paired(_ stack: NotchCalendarStack, _ countdown: NotchCalendarCountdown,
                        companion: NotchCompactActivity, title: String, remaining: String, now: Date,
                        showsJoin: Bool) -> some View {
        let footer = geometry.compactActivityUsesFooter
        let markInset = NotchCompanionMark.inset(companion, geometry: geometry)
        return HStack(spacing: 0) {
            Button { service.openActivity(companion.module) } label: {
                Group {
                    if geometry.compactActivityWingWidth >= 28 {
                        NotchCompanionMark(companion: companion, geometry: geometry)
                    }
                }
                .padding(.leading, footer ? max(rowInset, markInset) : markInset)
                .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                       alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(NotchCompanionMark.label(companion, language: l10n.language))
            .accessibilityHint(FeatureStrings.notch(l10n.language).open)
            Color.clear.frame(width: geometry.compactActivityCameraGap)
            HStack(spacing: NotchCalendarSupport.stripJoinSpacing) {
                if showsJoin { joinControl }
                Button { service.openCountdownEvent() } label: {
                    Self.clockMark(stack, countdown, remaining: remaining)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .modifier(countdownAccessibility(stack, countdown, title: title, now: now, showsJoin: showsJoin))
            }
            .padding(.trailing, footer ? rowInset : geometry.compactActivityEdgeInset(boxHeight: 9, radius: 0))
            .frame(width: geometry.compactActivityWingWidth, height: geometry.compactActivityContentHeight,
                   alignment: .trailing)
        }
    }

    /// Opens the meeting without expanding the island.
    private var joinControl: some View {
        NotchCalendarJoinControl(accessibilityTitle: text.joinMeeting) {
            service.joinCountdownMeeting()
        }
    }

    static func displayTitle(_ event: NotchCalendarEvent, untitled: String) -> String {
        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? untitled : title
    }

    /// The event's dot, or the "+1" for several, and the clock, as the
    /// island draws them beside another activity.
    static func clockMark(_ stack: NotchCalendarStack, _ countdown: NotchCalendarCountdown,
                          remaining: String) -> some View {
        HStack(spacing: NotchCalendarSupport.stripClockSpacing) {
            countMark(stack, shown: countdown)
            clock(remaining, ongoing: countdown.ongoing)
        }
    }

    /// The dot before the title, only while one event counts down; with
    /// several, the "+1" after the title says so instead.
    @ViewBuilder static func leadingDot(_ stack: NotchCalendarStack, shown: NotchCalendarCountdown,
                                        side: CGFloat = NotchCalendarSupport.stripDotWidth) -> some View {
        if stack.others == 0 { dot(shown.event, side: side) }
    }

    /// Where no title shows: the event's dot, or the "+1" for several.
    @ViewBuilder static func countMark(_ stack: NotchCalendarStack, shown: NotchCalendarCountdown,
                                       side: CGFloat = NotchCalendarSupport.stripDotWidth) -> some View {
        if stack.others > 0 { badge(stack.others) } else { dot(shown.event, side: side) }
    }

    /// A title that fades into the next event's when they take turns.
    private static func title(_ title: String, id: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1).truncationMode(.tail)
            .id(id)
            .transition(.opacity)
    }

    /// "+1": how many more events count down than the one shown.
    static func badge(_ others: Int) -> some View {
        Text("+\(others)")
            .font(Font(NotchCapsuleLayout.calendarBadgeFont as CTFont))
            .padding(.horizontal, NotchCapsuleLayout.calendarBadgePadding)
            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .fixedSize()
            .accessibilityHidden(true)
    }

    private static func dot(_ event: NotchCalendarEvent, side: CGFloat = NotchCalendarSupport.stripDotWidth) -> some View {
        Circle().fill(event.color.color).frame(width: side, height: side)
            .overlay { Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }

    /// Time left in an event under way takes the agenda's "happening now"
    /// color, so it never reads as a wait for the next one.
    private static func clock(_ remaining: String, ongoing: Bool) -> some View {
        Text(remaining)
            .font(.system(size: NotchCalendarSupport.stripClockSize, weight: .medium)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(ongoing ? Color.mint : Color.white)
            .modifier(NotchRollingDigits(value: remaining, countsDown: true, everySecond: false))
    }
}

/// Video icon that joins the meeting without opening the island. On a floating
/// capsule the activation overlay covers the strip, so hover tells the service
/// a click should join instead of opening Calendar.
struct NotchCalendarJoinControl: View {
    let accessibilityTitle: String
    var reportsCapsuleHover = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "video.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: NotchCalendarSupport.stripJoinWidth,
                       height: NotchCalendarSupport.stripJoinWidth)
                .background(.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .layoutPriority(2)
        .help(accessibilityTitle)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityIdentifier("notch.calendarJoin")
        .onHover { entered in
            guard reportsCapsuleHover else { return }
            NotchService.shared.hoverCalendarJoin(entered: entered)
        }
        .onDisappear {
            if reportsCapsuleHover { NotchService.shared.hoverCalendarJoin(entered: false) }
        }
    }
}

/// One control for the event: what it is, the time left and where it leads.
private struct NotchCountdownAccessibility: ViewModifier {
    let label: String
    let value: String
    let hint: String
    let help: String
    var join: String? = nil
    var onJoin: (() -> Void)? = nil

    func body(content: Content) -> some View {
        Group {
            if let join, let onJoin {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityValue(value)
                    .accessibilityHint(hint)
                    .help(help)
                    .accessibilityAction(named: Text(join), onJoin)
            } else {
                content
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityValue(value)
                    .accessibilityHint(hint)
                    .help(help)
            }
        }
    }
}

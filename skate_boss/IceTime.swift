//
//  IceTime.swift
//  skate_boss
//
//  How much of each hockey workout was on the ice, and the total.
//

import Foundation

// One hockey workout from Apple Health
struct Skate {
    // best first: when two apps recorded the same skate, the lower one is kept
    enum Source: Int {
        case tapeToTape, hockeyTracker, estimate
    }

    let start: Date
    let end: Date
    let iceSeconds: TimeInterval
    let source: Source

    // A workout without shift times counts as half ice, half bench
    static let estimatedShare = 0.5

    // duration: the workout's length without its pauses
    init(start: Date, end: Date, duration: TimeInterval, metadata: [String: Any]) {
        self.start = start
        self.end = end
        // an app that found no shifts at all says nothing about the ice time
        if let ice = Self.tapeToTapeIce(metadata), ice > 0 {
            iceSeconds = min(ice, duration)
            source = .tapeToTape
        }
        else if let ice = Self.hockeyTrackerIce(metadata), ice > 0 {
            iceSeconds = min(ice, duration)
            source = .hockeyTracker
        }
        else {
            iceSeconds = duration * Self.estimatedShare
            source = .estimate
        }
    }

    // Tape to Tape saves the total of its shifts
    static func tapeToTapeIce(_ metadata: [String: Any]) -> TimeInterval? {
        (metadata["ShiftTimeIceSeconds"] as? NSNumber)?.doubleValue
    }

    // Hockey Tracker saves its own JSON, with every shift. It isn't documented, so it may change.
    static func hockeyTrackerIce(_ metadata: [String: Any]) -> TimeInterval? {
        guard let text = metadata["hockeyTrackerMetadata"] as? String,
              let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let shifts = json["shifts"] as? [[String: Any]] else {
            return nil
        }
        return shifts.reduce(0) { total, shift in
            guard let start = (shift["startTime"] as? NSNumber)?.doubleValue,
                  let end = (shift["endTime"] as? NSNumber)?.doubleValue else {
                return total
            }
            return total + max(0, end - start)
        }
    }

    // The same skate recorded twice: they share at least half of the shorter one
    func isSameSkate(as other: Skate) -> Bool {
        isSame(start: other.start, end: other.end)
    }

    func isSame(start otherStart: Date, end otherEnd: Date) -> Bool {
        let shared = min(end, otherEnd).timeIntervalSince(max(start, otherStart))
        let shorter = min(end.timeIntervalSince(start), otherEnd.timeIntervalSince(otherStart))
        return shared > 0 && shared >= shorter / 2
    }

    // Each skate once, though two apps may have recorded it
    static func unique(_ skates: [Skate]) -> [Skate] {
        var kept: [Skate] = []
        // best source first, then the longest, so those win over their duplicates
        let ranked = skates.sorted {
            $0.source == $1.source
                ? $0.end.timeIntervalSince($0.start) > $1.end.timeIntervalSince($1.start)
                : $0.source.rawValue < $1.source.rawValue
        }
        for skate in ranked where !kept.contains(where: { $0.isSameSkate(as: skate) }) {
            kept.append(skate)
        }
        return kept
    }

    // to the minute, to tell one session from another
    var iceText: String {
        let minutes = Int((iceSeconds / 60).rounded())
        if minutes < 1 {
            return "Under a minute"
        }
        return "\(source == .estimate ? "About " : "")\(minutes) \(minutes == 1 ? "minute" : "minutes")"
    }
}

// Ice time added up over some stretch of time
struct IceTime: Equatable {
    var sessions = 0
    var seconds: TimeInterval = 0
    // sessions without shift times, counted at half their length
    var estimated = 0

    init() { }

    init(skates: [Skate]) {
        let kept = Skate.unique(skates)
        sessions = kept.count
        seconds = kept.reduce(0) { $0 + $1.iceSeconds }
        estimated = kept.filter { $0.source == .estimate }.count
    }

    // "45 minutes", "5½ hours", "16 hours": quarter hours up to one hour, then half hours while they matter
    var durationText: String {
        if seconds < 30 {
            return "0 minutes"
        }
        // a little ice time is still some, so never down to 0
        let minutes = max(15, Int((seconds / 900).rounded()) * 15)
        if minutes < 60 {
            return "\(minutes) minutes"
        }
        let hours = seconds / 3600
        if hours >= 9.75 {
            return "\(Int(hours.rounded())) hours"
        }
        let halves = Int((hours * 2).rounded())
        if halves == 2 {
            return "1 hour"
        }
        return "\(halves / 2)\(halves % 2 == 1 ? "½" : "") hours"
    }

    var sessionsText: String {
        sessions == 1 ? "1 session" : "\(sessions) sessions"
    }
}

// "Sharpened 3 weeks ago", by calendar days
func sharpenedText(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                       to: calendar.startOfDay(for: now)).day ?? 0
    switch days {
    case ...0:
        return "Sharpened today"
    case 1:
        return "Sharpened yesterday"
    case 2..<14:
        return "Sharpened \(days) days ago"
    default:
        return "Sharpened \(days / 7) weeks ago"
    }
}

// A day the skates were sharpened, and the skates on it: was it before or after each one?
// Choice 0 is before the first, 1 before the second, and so on; the last is after all of them.
struct SharpenDay {
    let start: Date
    // start and end of each skate that day, in order; one recorded by two apps is there once
    let skates: [(start: Date, end: Date)]
    private let nextDay: Date

    init(day: Date, skates all: [Skate], calendar: Calendar = .current) {
        start = calendar.startOfDay(for: day)
        nextDay = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        var groups: [[Skate]] = []
        for skate in all.sorted(by: { $0.start < $1.start }) where skate.start >= start && skate.start < nextDay {
            if let same = groups.firstIndex(where: { $0.contains { $0.isSameSkate(as: skate) } }) {
                groups[same].append(skate)
            }
            else {
                groups.append([skate])
            }
        }
        skates = groups.map { group in (group[0].start, group.map(\.end).max() ?? group[0].end) }
    }

    // the moment to count from; a skate that starts right then counts
    func date(for choice: Int) -> Date {
        if choice <= 0 || skates.isEmpty {
            return start
        }
        if choice < skates.count {
            return skates[choice].start
        }
        // a late game can end the next day, but the sharpening stays on this one
        return min(skates[skates.count - 1].end, nextDay.addingTimeInterval(-1))
    }

    func choice(for date: Date) -> Int {
        skates.filter { $0.start < date }.count
    }

    func label(for choice: Int) -> String {
        if skates.count == 1 {
            return choice == 0 ? "Before skating" : "After skating"
        }
        if choice < skates.count {
            return "Before the \(skates[choice].start.formatted(date: .omitted, time: .shortened)) skate"
        }
        return skates.count == 2 ? "After both" : "After all \(skates.count)"
    }
}

// From one sharpening to the next, or until now for the newest
struct SharpeningSpan: Identifiable {
    let sharpening: Sharpening
    let isCurrent: Bool
    let iceTime: IceTime
    var id: Date { sharpening.date }

    // newest first
    static func all(_ sharpenings: [Sharpening], skates: [Skate]) -> [SharpeningSpan] {
        let sorted = sharpenings.sorted { $0.date > $1.date }
        return sorted.enumerated().map { index, sharpening in
            let next = index == 0 ? Date.distantFuture : sorted[index - 1].date
            let during = skates.filter { $0.start >= sharpening.date && $0.start < next }
            return SharpeningSpan(sharpening: sharpening, isCurrent: index == 0, iceTime: IceTime(skates: during))
        }
    }

    // The middle of the finished ones, so one odd stretch doesn't move it. One without any
    // recorded skates says nothing. Nil until there are three.
    static func usual(_ spans: [SharpeningSpan]) -> IceTime? {
        let seconds = spans.filter { !$0.isCurrent && $0.iceTime.sessions > 0 }.map(\.iceTime.seconds).sorted()
        guard seconds.count >= 3 else { return nil }
        let middle = seconds.count / 2
        var usual = IceTime()
        usual.seconds = seconds.count % 2 == 1 ? seconds[middle] : (seconds[middle - 1] + seconds[middle]) / 2
        return usual
    }

    var text: String {
        if iceTime.sessions == 0 {
            return isCurrent ? "No skates yet" : "No skates recorded"
        }
        return isCurrent
            ? "\(iceTime.durationText) so far, \(iceTime.sessionsText)"
            : "Lasted \(iceTime.durationText), \(iceTime.sessionsText)"
    }
}

// "Sun, Nov 22", with the year when it isn't this one
func sharpeningDateText(_ date: Date, now: Date = Date()) -> String {
    let formatter = DateFormatter()
    let thisYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
    formatter.dateFormat = thisYear ? "EEE, MMM d" : "EEE, MMM d, yyyy"
    return formatter.string(from: date)
}

// How much ice time the skater wants between sharpenings
struct SharpeningGoal {
    static let standardHours = 10
    static let range = 1...60

    let hours: Int

    // 1 is time to sharpen; it can go over
    func fraction(_ iceTime: IceTime) -> Double {
        iceTime.seconds / (Double(hours) * 3600)
    }

    // about one skate: with less than this to go, the next one passes the goal
    static let oneSkate: TimeInterval = 30 * 60

    private func secondsLeft(_ iceTime: IceTime) -> TimeInterval {
        Double(hours) * 3600 - iceTime.seconds
    }

    func isReached(_ iceTime: IceTime) -> Bool {
        secondsLeft(iceTime) <= 0
    }

    func text(_ iceTime: IceTime) -> String {
        if isReached(iceTime) {
            return "Time to sharpen"
        }
        if secondsLeft(iceTime) < Self.oneSkate {
            return "Almost time to sharpen"
        }
        var left = IceTime()
        left.seconds = secondsLeft(iceTime)
        return "About \(left.durationText) to go"
    }
}

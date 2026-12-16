//
//  Sharpenings.swift
//  skate_boss
//
//  Every time the skates were sharpened, and how much ice time each one lasted.
//

import SwiftUI

struct Sharpening: Codable, Equatable, Identifiable {
    var date: Date
    // the radius of the hollow in sixteenths of an inch, 8 for 1/2"; nil if it wasn't given
    var hollow: Int?
    // the first sharpening of a new pair
    var newSkates = false
    var note = ""

    var id: Date { date }

    static let hollows = Array(5...16)

    static func hollowText(_ sixteenths: Int) -> String {
        if sixteenths == 16 { return "1\"" }
        var top = sixteenths, bottom = 16
        while top % 2 == 0 {
            top /= 2
            bottom /= 2
        }
        return "\(top)/\(bottom)\""
    }

    // "Sun, Oct 18 · 1/2\""
    var title: String {
        [sharpeningDateText(date), hollow.map(Self.hollowText)].compactMap { $0 }.joined(separator: " · ")
    }

    // "New skates · Profiled"; nil when there's nothing to say
    var details: String? {
        let parts = [newSkates ? "New skates" : "", note].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension Sharpening {
    // a detail that isn't there doesn't lose the date
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(Date.self, forKey: .date)
        hollow = try? values.decodeIfPresent(Int.self, forKey: .hollow)
        newSkates = (try? values.decodeIfPresent(Bool.self, forKey: .newSkates)) ?? false
        note = (try? values.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }
}

// Every sharpening, newest first. Ice time isn't saved: it always comes from Health.
final class Sharpenings: ObservableObject {
    @Published private(set) var all: [Sharpening] = []
    // hours on the ice between sharpenings
    @Published var goalHours: Int {
        didSet { defaults.set(goalHours, forKey: Self.goalKey) }
    }
    var goal: SharpeningGoal { SharpeningGoal(hours: goalHours) }

    private let defaults: UserDefaults
    private static let key = "sharpeningLog"
    private static let goalKey = "goalHours"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.integer(forKey: Self.goalKey)
        goalHours = SharpeningGoal.range.contains(saved) ? saved : SharpeningGoal.standardHours
        #if DEBUG
        if WorkoutsModel.demo {
            func sample(_ days: Int, _ hollow: Int, new: Bool = false, _ note: String = "") -> Sharpening {
                Sharpening(date: Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date(),
                           hollow: hollow, newSkates: new, note: note)
            }
            all = [sample(24, 8), sample(58, 8), sample(59, 12, new: true, "Profiled"), sample(90, 8), sample(126, 8)]
            return
        }
        #endif
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([Sharpening].self, from: data) {
            all = saved.sorted { $0.date > $1.date }
        }
        else if let dates = defaults.array(forKey: "sharpenings") as? [Date] {
            // from when only the dates were kept
            change(dates.map { Sharpening(date: $0) })
        }
        else if let only = defaults.object(forKey: "savedDate") as? Date {
            // from before there was a history
            change([Sharpening(date: only)])
        }
    }

    var latest: Sharpening? { all.first }

    func add(_ new: Sharpening) {
        change(all.filter { $0.date != new.date } + [new])
    }

    func replace(_ old: Sharpening, with new: Sharpening) {
        change(all.filter { $0.date != old.date && $0.date != new.date } + [new])
    }

    func delete(_ old: Sharpening) {
        change(all.filter { $0.date != old.date })
    }

    private func change(_ new: [Sharpening]) {
        all = new.sorted { $0.date > $1.date }
        #if DEBUG
        if WorkoutsModel.demo { return }
        #endif
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

// The list of sharpenings. Tap one to fix its date, swipe to delete it, + to add an old one.
struct HistoryPanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    @ObservedObject var sharpenings: Sharpenings

    private enum Editing: Identifiable {
        case new
        case existing(Sharpening)
        var id: Date {
            switch self {
            case .new: return .distantPast
            case .existing(let sharpening): return sharpening.date
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var editing: Editing?
    // all skates since the oldest sharpening; nil until they're read
    @State private var skates: [Skate]?
    @State private var failed = false

    private var spans: [SharpeningSpan] {
        SharpeningSpan.all(sharpenings.all, skates: skates ?? [])
    }

    private var usualHours: Int? {
        SharpeningSpan.usual(spans).map {
            min(max(Int(($0.seconds / 3600).rounded()), SharpeningGoal.range.lowerBound), SharpeningGoal.range.upperBound)
        }
    }

    // one list for each pair of skates, newest first
    private var pairs: [[SharpeningSpan]] {
        var pairs: [[SharpeningSpan]] = [[]]
        for span in spans {
            pairs[pairs.count - 1].append(span)
            if span.sharpening.newSkates {
                pairs.append([])
            }
        }
        return pairs.filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Stepper("Sharpen after about \(sharpenings.goalHours) \(sharpenings.goalHours == 1 ? "hour" : "hours")",
                            value: $sharpenings.goalHours, in: SharpeningGoal.range)
                    if skates != nil, let usual = usualHours, usual != sharpenings.goalHours {
                        Button("Use your usual, \(usual) \(usual == 1 ? "hour" : "hours")") { sharpenings.goalHours = usual }
                    }
                } footer: {
                    Text("Time on the ice, without the bench.")
                }
                Section {
                    rows(pairs.first ?? [])
                } header: {
                    if skates != nil, let usual = SharpeningSpan.usual(spans) {
                        Text("You usually go about \(usual.durationText)")
                            .font(.headline)
                            .foregroundColor(.primary)
                            .textCase(nil)
                            .padding(.bottom, 8)
                    }
                } footer: {
                    if sharpenings.all.isEmpty {
                        Text("No sharpenings yet. Tap + to add one.")
                    }
                    else if skates != nil && SharpeningSpan.usual(spans) == nil {
                        Text("Know when they were sharpened before? Tap + to add it. After a few, you'll see how long you usually go.")
                    }
                }
                ForEach(pairs.dropFirst(), id: \.first?.id) { pair in
                    Section("Earlier skates") { rows(pair) }
                }
            }
            .navigationTitle("Sharpenings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { editing = .new } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a sharpening")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editing) { editing in
                switch editing {
                case .new:
                    SharpenDatePanel(workoutsModel: workoutsModel, editing: nil, others: sharpenings.all,
                                     save: sharpenings.add)
                case .existing(let old):
                    SharpenDatePanel(workoutsModel: workoutsModel, editing: old,
                                     others: sharpenings.all.filter { $0 != old },
                                     save: { sharpenings.replace(old, with: $0) })
                }
            }
            .task(id: sharpenings.all.last?.date) {
                guard let oldest = sharpenings.all.last?.date else { return }
                let found = await workoutsModel.skates(since: oldest)
                if !Task.isCancelled {
                    skates = found
                    failed = found == nil
                }
            }
        }
    }

    private func rows(_ spans: [SharpeningSpan]) -> some View {
        ForEach(spans) { span in
            Button { editing = .existing(span.sharpening) } label: { row(span) }
                .swipeActions(allowsFullSwipe: false) {
                    Button("Delete", role: .destructive) { sharpenings.delete(span.sharpening) }
                }
        }
    }

    private func row(_ span: SharpeningSpan) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(span.sharpening.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                Text(skates == nil ? (failed ? "Couldn't read your workouts" : "Counting…") : span.text)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let details = span.sharpening.details {
                    Text(details)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundColor(Color(.tertiaryLabel))
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

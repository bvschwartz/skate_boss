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
    // the first sharpening of a new pair, from before there was a list of skates (see Locker)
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

// The list of sharpenings of one pair. Only for looking, until Edit is tapped: then tap one to fix it,
// swipe to delete it, + to add an old one.
struct HistoryPanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    @ObservedObject var locker: Locker
    let pairID: UUID
    // a pair was added
    var added: () -> Void = { }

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
    @State private var unlocked = false
    @State private var editing: Editing?
    @State private var deleting: Sharpening?
    @State private var addingSkates = false
    @State private var fixingWorn = false
    // nil until it's typed
    @State private var name: String?
    // all skates, in any pair, since this one's oldest sharpening; nil until they're read
    @State private var skates: [Skate]?
    @State private var failed = false

    // the panel closes before a pair can be deleted
    private var pair: SkatePair { locker.pair(pairID) ?? locker.current }
    private var hasOthers: Bool { locker.pairs.count > 1 }
    private var goalHours: Binding<Int> {
        Binding(get: { pair.goalHours }, set: { locker.setGoal(pairID, hours: $0) })
    }

    private var goalText: String { "\(pair.goalHours) \(pair.goalHours == 1 ? "hour" : "hours")" }

    private func load(since date: Date) async -> [Skate]? {
        await workoutsModel.skates(since: date).map { locker.worn.skates($0, in: pairID) }
    }

    private var spans: [SharpeningSpan] {
        SharpeningSpan.all(pair.sharpenings, skates: locker.worn.skates(skates ?? [], in: pairID))
    }

    private var usualHours: Int? {
        SharpeningSpan.usual(spans).map {
            min(max(Int(($0.seconds / 3600).rounded()), SharpeningGoal.range.lowerBound), SharpeningGoal.range.upperBound)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if unlocked && hasOthers {
                    Section("Name") {
                        TextField(pair.name, text: Binding(get: { name ?? pair.name },
                                                           set: { name = $0; locker.rename(pairID, $0) }))
                    }
                }
                Section {
                    if unlocked {
                        Stepper("Sharpen after about \(goalText)", value: goalHours, in: SharpeningGoal.range)
                    }
                    else {
                        LabeledContent("Sharpen after about", value: goalText)
                    }
                    if unlocked, skates != nil, let usual = usualHours, usual != pair.goalHours {
                        Button("Use your usual, \(usual) \(usual == 1 ? "hour" : "hours")") { locker.setGoal(pairID, hours: usual) }
                    }
                } footer: {
                    Text("Time on the ice, without the bench.")
                }
                Section {
                    rows(spans)
                } header: {
                    if skates != nil, let usual = SharpeningSpan.usual(spans) {
                        Text("You usually go about \(usual.durationText)")
                            .font(.headline)
                            .foregroundColor(.primary)
                            .textCase(nil)
                            .padding(.bottom, 8)
                    }
                } footer: {
                    if pair.sharpenings.isEmpty {
                        Text("No sharpenings yet. Tap \(unlocked ? "+" : "Edit, then +,") to add one.")
                    }
                    else if unlocked && skates != nil && SharpeningSpan.usual(spans) == nil {
                        Text("Know when they were sharpened before? Tap + to add it. After a few, you'll see how long you usually go.")
                    }
                }
                // with more than one, they're added in the list of skates
                if unlocked && !hasOthers {
                    Section {
                        Button("Add Another Pair of Skates") { addingSkates = true }
                    }
                }
                // rarely needed, so it's last
                if unlocked, hasOthers, let change = locker.worn.lastChange(to: pairID) {
                    Section {
                        Button { fixingWorn = true } label: {
                            HStack {
                                LabeledContent("Started wearing them", value: sharpeningDateText(locker.worn.changes[change].since))
                                chevron
                            }
                        }
                        .foregroundColor(.primary)
                    }
                }
            }
            .navigationTitle(hasOthers ? pair.name : "Sharpenings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if unlocked {
                        Button { editing = .new } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Add a sharpening")
                    }
                    else {
                        Button("Close") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(unlocked ? "Done" : "Edit") { withAnimation { unlocked.toggle() } }
                }
            }
            .alert("Delete this sharpening?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                   presenting: deleting) { old in
                Button("Delete", role: .destructive) { locker.delete(old, from: pairID) }
                Button("Cancel", role: .cancel) { }
            } message: { old in
                Text(old.title)
            }
            .sheet(item: $editing) { editing in
                switch editing {
                case .new:
                    SharpenDatePanel(load: load, editing: nil, others: pair.sharpenings,
                                     save: { locker.add($0, to: pairID) })
                case .existing(let old):
                    SharpenDatePanel(load: load, editing: old,
                                     others: pair.sharpenings.filter { $0 != old },
                                     save: { locker.replace(old, with: $0, in: pairID) })
                }
            }
            .sheet(isPresented: $addingSkates) {
                WearPanel(workoutsModel: workoutsModel, locker: locker, pair: nil) {
                    dismiss()
                    added()
                }
            }
            .sheet(isPresented: $fixingWorn) {
                WearPanel(workoutsModel: workoutsModel, locker: locker, pair: pair, fixing: locker.worn.lastChange(to: pairID))
            }
            .task(id: pair.sharpenings.last?.date) {
                guard let oldest = pair.sharpenings.last?.date else { return }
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
            if unlocked {
                Button { editing = .existing(span.sharpening) } label: { row(span) }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Delete") { deleting = span.sharpening }
                            .tint(.red)
                    }
            }
            else {
                row(span)
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.bold())
            .foregroundColor(Color(.tertiaryLabel))
            .accessibilityHidden(true)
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
                if !span.sharpening.note.isEmpty {
                    Text(span.sharpening.note)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            if unlocked {
                chevron
            }
        }
        .contentShape(Rectangle())
    }
}

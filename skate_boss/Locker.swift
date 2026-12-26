//
//  Locker.swift
//  skate_boss
//
//  The skater's pairs of skates, and which pair was worn when.
//

import SwiftUI

struct SkatePair: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    // hours on the ice between sharpenings
    var goalHours = SharpeningGoal.standardHours
    // newest first
    var sharpenings: [Sharpening] = []

    static let standardName = "My skates"

    var latest: Sharpening? { sharpenings.first }
    var goal: SharpeningGoal { SharpeningGoal(hours: goalHours) }
}

// Which pair was worn when. Health doesn't know, so each change of skates is kept here.
struct Worn: Codable, Equatable {
    struct Change: Codable, Equatable {
        let pair: UUID
        let since: Date
    }
    // oldest first; the first one goes back forever
    private(set) var changes: [Change]

    // One session that doesn't follow the changes, such as a single skate in the old pair.
    // A nil pair is not a skate at all, such as a test.
    struct Exception: Codable, Equatable {
        let start: Date
        let end: Date
        let pair: UUID?
    }
    private(set) var exceptions: [Exception] = []

    init(_ pair: UUID) {
        changes = [Change(pair: pair, since: .distantPast)]
    }

    // saved before there were exceptions, they're missing
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        changes = try values.decode([Change].self, forKey: .changes)
        exceptions = try values.decodeIfPresent([Exception].self, forKey: .exceptions) ?? []
    }

    var current: UUID { changes[changes.count - 1].pair }

    // From this date until now, whatever was said about that time before
    mutating func wear(_ pair: UUID, since date: Date) {
        changes.removeAll { $0.since >= date && $0.since != .distantPast }
        if current != pair {
            changes.append(Change(pair: pair, since: date))
        }
    }

    // the last time this pair was put on; nil if it never was, or always worn
    func lastChange(to pair: UUID) -> Int? {
        changes.lastIndex { $0.pair == pair && $0.since != .distantPast }
    }

    // when the pair after this change was put on; nil if there's none
    func end(of index: Int) -> Date? {
        index + 1 < changes.count ? changes[index + 1].since : nil
    }

    // A pair was put on another day than it says. The next change stays.
    mutating func move(_ index: Int, to date: Date) {
        guard changes.indices.contains(index), changes[index].since != .distantPast, date < end(of: index) ?? .distantFuture else { return }
        let later = changes[(index + 1)...]
        let pair = changes[index].pair
        changes.removeSubrange(index...)
        wear(pair, since: date)
        changes += later
    }

    func pair(at date: Date) -> UUID {
        (changes.last { $0.since <= date } ?? changes[0]).pair
    }

    // nil when it's not a skate. Another app's recording of the same session goes along with it.
    func pair(for skate: Skate) -> UUID? {
        if let exception = exceptions.first(where: { skate.isSame(start: $0.start, end: $0.end) }) {
            return exception.pair
        }
        return pair(at: skate.start)
    }

    // Only this session. The usual pair for that day needs no exception.
    mutating func set(_ skate: Skate, to pair: UUID?) {
        exceptions.removeAll { skate.isSame(start: $0.start, end: $0.end) }
        if pair != self.pair(at: skate.start) {
            exceptions.append(Exception(start: skate.start, end: skate.end, pair: pair))
        }
    }

    func skates(_ skates: [Skate], in pair: UUID) -> [Skate] {
        skates.filter { self.pair(for: $0) == pair }
    }
}

// All the pairs. Ice time isn't saved: it always comes from Health.
final class Locker: ObservableObject {
    private struct Contents: Codable, Equatable {
        var pairs: [SkatePair]
        var worn: Worn
    }
    @Published private var contents: Contents {
        didSet { save() }
    }

    private let defaults: UserDefaults
    private static let key = "locker"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.integer(forKey: "goalHours")
        let goal = SharpeningGoal.range.contains(saved) ? saved : SharpeningGoal.standardHours
        #if DEBUG
        if WorkoutsModel.demo {
            func sample(_ days: Int, _ hollow: Int, new: Bool = false, _ note: String = "") -> Sharpening {
                Sharpening(date: Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date(),
                           hollow: hollow, newSkates: new, note: note)
            }
            contents = Self.split([sample(24, 8), sample(47, 8), sample(75, 8, "Nick on the left blade"),
                                   sample(103, 12, new: true, "Profiled"), sample(130, 8)], goalHours: goal)
            // one skate back on the old pair
            contents.worn.set(WorkoutsModel.demoSkates(since: nil)[3], to: contents.pairs[1].id)
            return
        }
        #endif
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Contents.self, from: data),
           !saved.worn.changes.isEmpty, saved.pairs.contains(where: { $0.id == saved.worn.current }) {
            contents = saved
        }
        else {
            contents = Self.split(Self.oldLog(defaults), goalHours: goal)
            save()
        }
    }

    // from when there was one list of sharpenings, and before that only dates
    private static func oldLog(_ defaults: UserDefaults) -> [Sharpening] {
        if let data = defaults.data(forKey: "sharpeningLog"),
           let saved = try? JSONDecoder().decode([Sharpening].self, from: data) {
            return saved
        }
        if let dates = defaults.array(forKey: "sharpenings") as? [Date] {
            return dates.map { Sharpening(date: $0) }
        }
        return (defaults.object(forKey: "savedDate") as? Date).map { [Sharpening(date: $0)] } ?? []
    }

    // A sharpening marked "New skates" starts another pair, worn from then on. The skates before
    // the first mark are a pair too, even with no sharpenings.
    private static func split(_ log: [Sharpening], goalHours: Int) -> Contents {
        var pairs = [SkatePair(name: SkatePair.standardName, goalHours: goalHours)]
        var worn = Worn(pairs[0].id)
        for var sharpening in log.sorted(by: { $0.date < $1.date }) {
            if sharpening.newSkates {
                pairs.insert(SkatePair(name: "", goalHours: goalHours), at: 0)
                worn.wear(pairs[0].id, since: sharpening.date)
                sharpening.newSkates = false
            }
            pairs[0].sharpenings.insert(sharpening, at: 0)
        }
        if pairs.count > 1 {
            for index in pairs.indices {
                pairs[index].name = index == 0 ? "New skates" : index == 1 ? "Old skates" : "Old skates \(index)"
            }
        }
        return Contents(pairs: pairs, worn: worn)
    }

    private func save() {
        #if DEBUG
        if WorkoutsModel.demo { return }
        #endif
        if let data = try? JSONEncoder().encode(contents) {
            defaults.set(data, forKey: Self.key)
        }
    }

    var pairs: [SkatePair] { contents.pairs }
    var worn: Worn { contents.worn }
    // the pair being worn
    var current: SkatePair { pair(worn.current) ?? pairs[0] }

    func pair(_ id: UUID) -> SkatePair? { pairs.first { $0.id == id } }

    // a nil date is a pair that isn't worn yet
    func add(_ pair: SkatePair, wornSince date: Date?) {
        var new = contents
        new.pairs.append(pair)
        if let date = date {
            new.worn.wear(pair.id, since: date)
        }
        contents = new
    }

    func wear(_ id: UUID, since date: Date) {
        contents.worn.wear(id, since: date)
    }

    func moveChange(_ index: Int, to date: Date) {
        contents.worn.move(index, to: date)
    }

    func set(_ skate: Skate, to pair: UUID?) {
        contents.worn.set(skate, to: pair)
    }

    // Its changes of skates stay, so its ice time doesn't land on another pair
    func delete(_ id: UUID) {
        guard id != worn.current else { return }
        contents.pairs.removeAll { $0.id == id }
    }

    func rename(_ id: UUID, _ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            change(id) { $0.name = name }
        }
    }

    func setGoal(_ id: UUID, hours: Int) {
        change(id) { $0.goalHours = hours }
    }

    func add(_ new: Sharpening, to id: UUID) {
        change(id) { $0.sharpenings = $0.sharpenings.filter { $0.date != new.date } + [new] }
    }

    func replace(_ old: Sharpening, with new: Sharpening, in id: UUID) {
        change(id) { $0.sharpenings = $0.sharpenings.filter { $0.date != old.date && $0.date != new.date } + [new] }
    }

    func delete(_ old: Sharpening, from id: UUID) {
        change(id) { $0.sharpenings.removeAll { $0.date == old.date } }
    }

    private func change(_ id: UUID, _ edit: (inout SkatePair) -> Void) {
        guard let index = pairs.firstIndex(where: { $0.id == id }) else { return }
        var pair = pairs[index]
        edit(&pair)
        pair.sharpenings.sort { $0.date > $1.date }
        contents.pairs[index] = pair
    }
}

// The list of skates. Tap a pair for its sharpenings and name, swipe to delete it.
struct SkatesPanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    @ObservedObject var locker: Locker
    // a pair was added
    let added: () -> Void

    private enum Panel: Identifiable {
        case add
        case history(UUID)
        var id: String {
            switch self {
            case .add: return "add"
            case .history(let id): return "history \(id)"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var panel: Panel?
    @State private var deleting: SkatePair?
    // all skates since the earliest of the last sharpenings; nil until they're read
    @State private var skates: [Skate]?
    @State private var failed = false

    private var oldest: Date? { locker.pairs.compactMap { $0.latest?.date }.min() }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(locker.pairs) { pair in
                        row(pair)
                            .swipeActions(allowsFullSwipe: false) {
                                if pair.id != locker.worn.current {
                                    Button("Delete") { deleting = pair }
                                        .tint(.red)
                                }
                            }
                    }
                } footer: {
                    Text("Your ice time counts toward the pair you're wearing.")
                }
                Section {
                    Button("Add Skates") { panel = .add }
                }
            }
            .navigationTitle("Your Skates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Delete “\(deleting?.name ?? "")”?",
                   isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                   presenting: deleting) { pair in
                Button("Delete", role: .destructive) { locker.delete(pair.id) }
                Button("Cancel", role: .cancel) { }
            } message: { _ in
                Text("Their sharpening history will be deleted too. Their ice time won't move to other skates.")
            }
            .sheet(item: $panel) { panel in
                switch panel {
                case .add:
                    WearPanel(workoutsModel: workoutsModel, locker: locker, pair: nil) {
                        dismiss()
                        added()
                    }
                case .history(let id):
                    HistoryPanel(workoutsModel: workoutsModel, locker: locker, pairID: id)
                }
            }
            .task(id: oldest) {
                guard let oldest = oldest else { return }
                let found = await workoutsModel.skates(since: oldest)
                if !Task.isCancelled {
                    skates = found
                    failed = found == nil
                }
            }
        }
    }

    private func row(_ pair: SkatePair) -> some View {
        Button { panel = .history(pair.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pair.name)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(text(pair))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    if pair.id == locker.worn.current {
                        Text("Wearing now")
                            .font(.subheadline.weight(.semibold))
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

    private func text(_ pair: SkatePair) -> String {
        guard let last = pair.latest?.date else { return "No sharpenings yet" }
        let when = sharpenedText(last)
        guard let skates = skates else { return failed ? "Couldn't read your workouts" : when }
        let iceTime = IceTime(skates: locker.worn.skates(skates, in: pair.id).filter { $0.start >= last })
        return "\(iceTime.durationText), \(when.prefix(1).lowercased() + when.dropFirst())"
    }
}

// The day a pair was put on. For a new pair, its name too.
struct WearPanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    @ObservedObject var locker: Locker
    // nil to add one
    let pair: SkatePair?
    // the change of skates to fix (see Worn); nil for one that's new
    var fixing: Int? = nil
    var saved: () -> Void = { }

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var otherName = ""
    @State private var wearing = true
    @State private var date = Date()
    // before or after skating, once it's tapped (see SharpenDay)
    @State private var picked: Int?
    // the skates since the start of a day; nil skates if Health couldn't say
    @State private var loaded: (day: Date, skates: [Skate]?)?
    @State private var latest = Date()

    private var day: Date { Calendar.current.startOfDay(for: date) }
    private var isLoaded: Bool { loaded?.day == day }
    private var skates: [Skate]? { isLoaded ? loaded?.skates : nil }
    private var wearDay: SharpenDay { SharpenDay(day: day, skates: skates ?? []) }
    private var since: Date { wearDay.date(for: choice) }
    private var fixingDate: Date? { fixing.map { locker.worn.changes[$0].since } }
    // when the next pair was put on, for an earlier change
    private var end: Date? { fixing.flatMap(locker.worn.end) }
    // what saving would count toward this pair, without sessions set to another one
    private func iceTime(_ skates: [Skate]) -> IceTime {
        var worn = locker.worn
        let id = pair?.id ?? UUID()
        if let fixing = fixing {
            worn.move(fixing, to: since)
        }
        else {
            worn.wear(id, since: since)
        }
        return IceTime(skates: worn.skates(skates, in: id).filter { $0.start >= since && $0.start < end ?? .distantFuture })
    }
    // before skating, unless the day being fixed says otherwise
    private var choice: Int {
        picked ?? fixingDate.flatMap { Calendar.current.isDate($0, inSameDayAs: date) ? wearDay.choice(for: $0) : nil } ?? 0
    }
    // the first pair never needed a name until now
    private var namesOther: Bool { pair == nil && locker.pairs.count == 1 }

    private var canSave: Bool {
        (pair != nil || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) && (!wearing || isLoaded && since < end ?? .distantFuture)
    }

    var body: some View {
        NavigationStack {
            Form {
                if pair == nil {
                    Section("Name") {
                        TextField("Such as New skates", text: $name)
                    }
                    if namesOther {
                        Section("Name of the skates you already have here") {
                            TextField(locker.current.name, text: $otherName)
                        }
                    }
                    Section {
                        Toggle("I'm wearing the added skates now", isOn: $wearing)
                    }
                }
                if wearing {
                    Section(end == nil ? "Wearing them since" : "Started wearing them") {
                        DatePicker("Day", selection: $date, in: ...latest, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    }
                    if !wearDay.skates.isEmpty {
                        Section {
                            Picker("Changed skates", selection: Binding(get: { choice }, set: { picked = $0 })) {
                                ForEach(0...wearDay.skates.count, id: \.self) { choice in
                                    Text(wearDay.label(for: choice)).tag(choice)
                                }
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                        } header: {
                            Text("You skated that day. Did you change skates:")
                                .textCase(nil)
                        }
                    }
                    Section {
                        if let skates = skates {
                            let iceTime = iceTime(skates)
                            LabeledContent(iceTime.sessionsText, value: iceTime.durationText)
                        }
                        else {
                            Text(isLoaded ? "Couldn't read your workouts" : "Counting…")
                                .foregroundColor(.secondary)
                        }
                    } header: {
                        Text(end.map { "Until you changed, \(sharpeningDateText($0))" } ?? "Since then")
                    } footer: {
                        Text("This counts toward \(pair.map { "“\($0.name)”" } ?? "the added skates").")
                    }
                }
            }
            .navigationTitle(pair?.name ?? "Add Skates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
            .onChange(of: day) { _ in picked = nil }
            .onAppear {
                if let end = end {
                    latest = min(latest, end.addingTimeInterval(-1))
                }
                date = min(fixingDate ?? date, latest)
            }
            .task(id: day) {
                let day = day
                let skates = await workoutsModel.skates(since: day)
                // another day may have been picked meanwhile
                if !Task.isCancelled {
                    loaded = (day, skates?.filter { locker.worn.pair(for: $0) != nil })
                }
            }
        }
    }

    private func save() {
        if let fixing = fixing {
            locker.moveChange(fixing, to: since)
        }
        else if let pair = pair {
            locker.wear(pair.id, since: since)
        }
        else {
            if namesOther {
                locker.rename(locker.current.id, otherName)
            }
            locker.add(SkatePair(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                 goalHours: locker.current.goalHours),
                       wornSince: wearing ? since : nil)
        }
        dismiss()
        saved()
    }
}

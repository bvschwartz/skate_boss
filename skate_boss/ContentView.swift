//
//  ContentView.swift
//  skate_boss
//
//  Created by Bruce Schwartz on 4/10/23.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) var scenePhase
    @StateObject private var workoutsModel = WorkoutsModel()
    @StateObject private var locker = Locker()
    @State private var panel: Panel?
    @State private var confirmingJustSharpened = false
    @State private var askingWorn = false
    // the pair on the screen; nil for the one being worn
    @State private var shown: UUID?

    private enum Panel: Identifiable {
        case skates, sessions, history, pickDate, wear
        var id: Self { self }
    }

    // what's counted on this screen; a change of skates counts again
    private struct Counted: Equatable {
        let since: Date?
        let pair: UUID
        let worn: Worn
    }
    private var counted: Counted { Counted(since: lastDate, pair: pair.id, worn: locker.worn) }

    // the skates on the screen, which may not be the ones being worn
    private var pair: SkatePair { shown.flatMap(locker.pair) ?? locker.current }
    private var hasOthers: Bool { locker.pairs.count > 1 }

    // when the skates were last sharpened; nil until it's first set
    private var lastDate: Date? { pair.latest?.date }

    var sourceText: String {
        let iceTime = workoutsModel.iceTime
        let source = "Ice time comes from the hockey workouts in Apple Health."
        if lastDate == nil || iceTime.estimated == 0 {
            return source
        }
        let which = iceTime.estimated == iceTime.sessions ? "They have" : "\(iceTime.estimated) of them \(iceTime.estimated == 1 ? "has" : "have")"
        return source + " \(which) no shift times, so half the workout is counted."
    }

    private func count() {
        let counted = counted
        workoutsModel.getWorkouts(since: counted.since) { counted.worn.skates($0, in: counted.pair) }
    }

    private func load(since date: Date) async -> [Skate]? {
        let counted = counted
        return await workoutsModel.skates(since: date).map { counted.worn.skates($0, in: counted.pair) }
    }

    // on a day with skating, whether it was before or after has to be asked
    private func wearToday() {
        let today = Calendar.current.startOfDay(for: Date())
        let pair = pair.id
        Task { @MainActor in
            if let skates = await workoutsModel.skates(since: today), !skates.isEmpty {
                panel = .wear
            }
            else {
                locker.wear(pair, since: today)
            }
        }
    }

    private func showAdded() {
        shown = locker.pairs.last?.id
    }

    func justSharpened() {
        // a second tap on the same day, with no skating in between, is the same sharpening
        if let last = pair.latest, Calendar.current.isDateInToday(last.date), workoutsModel.iceTime.sessions == 0 {
            var again = last
            again.date = Date()
            locker.replace(last, with: again, in: pair.id)
        }
        else {
            // most people stay with one hollow; it can be changed in the history
            locker.add(Sharpening(date: Date(), hollow: pair.latest?.hollow), to: pair.id)
        }
    }

    // centered, and scrolls when it doesn't fit (small iPhones, large text)
    var body: some View {
        GeometryReader { screen in
            ScrollView {
                content
                    .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if (newPhase == .active) {
                count()
            }
        }
        .onChange(of: counted) { _ in
            count()
        }
        .sheet(item: $panel) { panel in
            switch panel {
            case .skates:
                SkatesPanel(workoutsModel: workoutsModel, locker: locker, added: showAdded)
            case .sessions:
                SessionsPanel(workoutsModel: workoutsModel, locker: locker)
            case .history:
                HistoryPanel(workoutsModel: workoutsModel, locker: locker, pairID: pair.id, added: showAdded)
            case .wear:
                WearPanel(workoutsModel: workoutsModel, locker: locker, pair: pair)
            case .pickDate:
                SharpenDatePanel(load: load, editing: nil, others: pair.sharpenings,
                                 save: { locker.add($0, to: pair.id) })
            }
        }
        .alert("When did you start wearing “\(pair.name)”?", isPresented: $askingWorn) {
            Button("Today") { wearToday() }
            Button("Pick a Date") { panel = .wear }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Ice time from then on counts toward them.")
        }
        .alert(hasOthers ? "Were “\(pair.name)” just sharpened?" : "Were your skates just sharpened?", isPresented: $confirmingJustSharpened) {
            Button("Yes, Just Now") { justSharpened() }
            Button("Earlier, Pick a Date") { panel = .pickDate }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(workoutsModel.iceTime.sessions == 0
                 ? "You haven't skated since the last sharpening."
                 : "Your ice time will start over. The \(workoutsModel.iceTime.durationText) so far will be in your history.")
        }
    }

    // Tap the name to see another pair
    private var pairMenu: some View {
        Menu {
            Picker("Skates", selection: Binding(get: { pair.id }, set: { shown = $0 })) {
                ForEach(locker.pairs) { Text($0.name).tag($0.id) }
            }
            Button("All Sessions") { panel = .sessions }
            Button("Edit Skates") { panel = .skates }
        } label: {
            HStack(spacing: 4) {
                Text(pair.name)
                Image(systemName: "chevron.down")
                    .font(.footnote.bold())
                    .accessibilityHidden(true)
            }
            .font(.title3)
        }
        .accessibilityHint("Shows another pair")
    }

    var content: some View {
        VStack {
            Text("Skate Boss")
                .font(.largeTitle)
                .bold()
            if hasOthers {
                pairMenu
            }
            IceRing(fraction: lastDate == nil || !workoutsModel.initialized
                    ? 0 : pair.goal.fraction(workoutsModel.iceTime))
                .frame(width: 150, height: 150)
                .padding()
            if !workoutsModel.initialized {
                Text(workoutsModel.problem ?? "Fetching workout data")
                    .padding()
            }
            else if (workoutsModel.noData) {
                Text("No hockey workouts found.")
                    .padding()
                Text("Are you recording your hockey workouts?")
                    .padding()
                Text("Can Skate Boss read your workouts? Check in Settings → Privacy & Security → Health → Skate Boss.")
                    .padding()
            }
            else {
                if let lastDate = lastDate {
                    Text(workoutsModel.iceTime.durationText)
                        .font(.system(.largeTitle, design: .rounded))
                        .bold()
                    Text("on the ice in \(workoutsModel.iceTime.sessionsText)")
                        .font(.title3)
                    Text(pair.goal.text(workoutsModel.iceTime))
                        .font(.title3.weight(.semibold))
                        .foregroundColor(pair.goal.isReached(workoutsModel.iceTime) ? .red : .secondary)
                        .padding(.top, 2)

                    Text(sharpenedText(lastDate))
                        .font(.title3)
                        .padding(.top, 16)
                    Text(sharpeningDateText(lastDate))
                        .foregroundColor(.secondary)
                        .padding(.bottom, 16)
                }
                else {
                    Text("When were your skates last sharpened?")
                        .padding()
                }

                Button("Just Sharpened") {
                    // nothing to lose the first time, so no question
                    if lastDate == nil {
                        justSharpened()
                    }
                    else {
                        confirmingJustSharpened = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(lastDate == nil ? "Pick a Date" : "History") {
                    panel = lastDate == nil ? .pickDate : .history
                }
                .padding(.top, 12)

                if pair.id != locker.worn.current {
                    Text("You're wearing “\(locker.current.name)” now.")
                        .foregroundColor(.secondary)
                        .padding(.top, 20)
                    Button("I'm Wearing These Now") { askingWorn = true }
                        .padding(.top, 2)
                }

                Text(sourceText)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.top, 24)
            }
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

// The app's icon, with the ring filling up as the ice time gets close to the goal
struct IceRing: View {
    let fraction: Double

    private static let parts: [(from: Double, to: Double, color: Color)] = [
        (0, 0.6, Color(red: 0.184, green: 0.722, blue: 0.651)),
        (0.6, 0.85, Color(red: 1, green: 0.690, blue: 0.180)),
        (0.85, 1, Color(red: 0.941, green: 0.314, blue: 0.180)),
    ]

    var body: some View {
        GeometryReader { box in
            let size = min(box.size.width, box.size.height)
            let line = StrokeStyle(lineWidth: size * 0.072, lineCap: .round)
            ZStack {
                LinearGradient(colors: [Color(red: 0.918, green: 0.965, blue: 0.984),
                                        Color(red: 0.749, green: 0.878, blue: 0.933)],
                               startPoint: .top, endPoint: .bottom)
                ZStack {
                    Circle().stroke(.white, style: line)
                    ForEach(Self.parts, id: \.from) { part in
                        if fraction > part.from {
                            Circle()
                                .trim(from: part.from, to: min(part.to, fraction))
                                .stroke(part.color, style: line)
                                .rotationEffect(.degrees(-90))
                        }
                    }
                }
                .padding(size * 0.11)
                Image("SkateOnly")
                    .resizable()
            }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        }
        .accessibilityHidden(true)
    }
}

// A month calendar, what the count would be, and the details of the sharpening. No time of day: it only matters on a day
// with skating, and then the question is whether the sharpening came before or after.
struct SharpenDatePanel: View {
    // the pair's skates since a date; nil if Health can't say
    let load: (Date) async -> [Skate]?
    // the sharpening being changed; nil for a new one
    let editing: Sharpening?
    // the rest of the sharpenings
    let others: [Sharpening]
    let save: (Sharpening) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    // before or after skating, once it's tapped (see SharpenDay)
    @State private var picked: Int?
    @State private var hollow: Int?
    @State private var hollowTouched = false
    @State private var note: String
    @FocusState private var typingNote: Bool
    // the skates since the start of a day; nil skates if Health couldn't say
    @State private var loaded: (day: Date, skates: [Skate]?)?
    // no sharpening in the future
    private let latest: Date

    init(load: @escaping (Date) async -> [Skate]?, editing: Sharpening?, others: [Sharpening], save: @escaping (Sharpening) -> Void) {
        self.load = load
        self.editing = editing
        self.others = others
        self.save = save
        let now = Date()
        latest = now
        _date = State(initialValue: min(editing?.date ?? now, now))
        _hollow = State(initialValue: editing?.hollow)
        _note = State(initialValue: editing?.note ?? "")
    }

    private var day: Date { Calendar.current.startOfDay(for: date) }
    // an answer about another day doesn't count
    private var isLoaded: Bool { loaded?.day == day }
    private var skates: [Skate]? { isLoaded ? loaded?.skates : nil }
    private var sharpenDay: SharpenDay { SharpenDay(day: day, skates: skates ?? []) }

    private var savedOnThisDay: Date? {
        (editing?.date).flatMap { Calendar.current.isDate($0, inSameDayAs: date) ? $0 : nil }
    }

    // before skating, unless the saved date says otherwise
    private var choice: Int {
        picked ?? savedOnThisDay.map { sharpenDay.choice(for: $0) } ?? 0
    }

    private var sharpened: Date {
        // keep the exact moment from Just Sharpened when nothing was changed
        if let saved = savedOnThisDay, sharpenDay.choice(for: saved) == choice {
            return saved
        }
        return sharpenDay.date(for: choice)
    }

    // an older date counts up to the sharpening after it
    private var next: Date? { others.map(\.date).filter { $0 > sharpened }.min() }

    // the same day, with no skating in between
    private var isDuplicate: Bool {
        others.contains { Calendar.current.isDate($0.date, inSameDayAs: date) && sharpenDay.choice(for: $0.date) == choice }
    }

    // a new sharpening starts with the hollow of the one before it
    private var shownHollow: Int? {
        if editing != nil || hollowTouched {
            return hollow
        }
        return others.filter { $0.date < sharpened }.max { $0.date < $1.date }?.hollow
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                Form {
                    Section {
                        DatePicker("Day", selection: $date, in: ...latest, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                    }
                    if !sharpenDay.skates.isEmpty {
                        Section {
                            Picker("Sharpened", selection: Binding(get: { choice }, set: { picked = $0 })) {
                                ForEach(0...sharpenDay.skates.count, id: \.self) { choice in
                                    Text(sharpenDay.label(for: choice)).tag(choice)
                                }
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                        } header: {
                            Text("You skated that day. Were they sharpened:")
                                .textCase(nil)
                        }
                    }
                    Section(next.map { "Until the next one, \(sharpeningDateText($0))" } ?? "Since then") {
                        if isLoaded && isDuplicate {
                            Text("This sharpening is already in your history.")
                                .foregroundColor(.secondary)
                        }
                        else if let skates = skates {
                            let iceTime = IceTime(skates: skates.filter { $0.start >= sharpened && $0.start < next ?? .distantFuture })
                            LabeledContent(iceTime.sessionsText, value: iceTime.durationText)
                        }
                        else {
                            Text(isLoaded ? "Couldn't read your workouts" : "Counting…")
                                .foregroundColor(.secondary)
                        }
                    }
                    Section("Details (optional)") {
                        Picker("Hollow", selection: Binding(get: { shownHollow },
                                                            set: { hollow = $0; hollowTouched = true })) {
                            Text("Not set").tag(Int?.none)
                            ForEach(Sharpening.hollows, id: \.self) { hollow in
                                Text(Sharpening.hollowText(hollow)).tag(Int?.some(hollow))
                            }
                        }
                        TextField("Note, such as the shop or a profile", text: $note)
                            .focused($typingNote)
                            .submitLabel(.done)
                            .id("note")
                    }
                }
                // the keyboard would cover the note; it has to be up before this can scroll
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                    if typingNote {
                        withAnimation { scroller.scrollTo("note", anchor: .bottom) }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Add Sharpening" : "Sharpened")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(Sharpening(date: sharpened, hollow: shownHollow,
                                        note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                        dismiss()
                    }
                    .disabled(!isLoaded || isDuplicate)
                }
            }
            .onChange(of: day) { _ in picked = nil }
            .task(id: day) {
                let day = day
                let skates = await load(day)
                // another day may have been picked meanwhile
                if !Task.isCancelled {
                    loaded = (day, skates)
                }
            }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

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
    @StateObject private var sharpenings = Sharpenings()
    @State private var panel: Panel?
    @State private var confirmingJustSharpened = false

    private enum Panel: Identifiable {
        case history, pickDate
        var id: Self { self }
    }

    // when the skates were last sharpened; nil until it's first set
    private var lastDate: Date? { sharpenings.latest?.date }

    var sourceText: String {
        let iceTime = workoutsModel.iceTime
        let source = "Ice time comes from the hockey workouts in Apple Health."
        if lastDate == nil || iceTime.estimated == 0 {
            return source
        }
        let which = iceTime.estimated == iceTime.sessions ? "They have" : "\(iceTime.estimated) of them \(iceTime.estimated == 1 ? "has" : "have")"
        return source + " \(which) no shift times, so half the workout is counted."
    }

    func justSharpened() {
        // a second tap on the same day, with no skating in between, is the same sharpening
        if let last = sharpenings.latest, Calendar.current.isDateInToday(last.date), workoutsModel.iceTime.sessions == 0 {
            var again = last
            again.date = Date()
            sharpenings.replace(last, with: again)
        }
        else {
            // most people stay with one hollow; it can be changed in the history
            sharpenings.add(Sharpening(date: Date(), hollow: sharpenings.latest?.hollow))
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
                workoutsModel.getWorkouts(since: lastDate)
            }
        }
        .onChange(of: lastDate) { latest in
            workoutsModel.getWorkouts(since: latest)
        }
        .sheet(item: $panel) { panel in
            switch panel {
            case .history:
                HistoryPanel(workoutsModel: workoutsModel, sharpenings: sharpenings)
            case .pickDate:
                SharpenDatePanel(workoutsModel: workoutsModel, editing: nil, others: sharpenings.all,
                                 save: sharpenings.add)
            }
        }
        .alert("Were your skates just sharpened?", isPresented: $confirmingJustSharpened) {
            Button("Yes, Just Now") { justSharpened() }
            Button("Earlier, Pick a Date") { panel = .pickDate }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(workoutsModel.iceTime.sessions == 0
                 ? "You haven't skated since the last sharpening."
                 : "Your ice time will start over. The \(workoutsModel.iceTime.durationText) so far will be in your history.")
        }
    }

    var content: some View {
        VStack {
            Text("Skate Boss")
                .font(.largeTitle)
                .bold()
            IceRing(fraction: lastDate == nil || !workoutsModel.initialized
                    ? 0 : sharpenings.goal.fraction(workoutsModel.iceTime))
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
                    Text(sharpenings.goal.text(workoutsModel.iceTime))
                        .font(.title3.weight(.semibold))
                        .foregroundColor(sharpenings.goal.isReached(workoutsModel.iceTime) ? .red : .secondary)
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
    @ObservedObject var workoutsModel: WorkoutsModel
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
    @State private var newSkates: Bool
    @State private var note: String
    @FocusState private var typingNote: Bool
    // the skates since the start of a day; nil skates if Health couldn't say
    @State private var loaded: (day: Date, skates: [Skate]?)?
    // no sharpening in the future
    private let latest: Date

    init(workoutsModel: WorkoutsModel, editing: Sharpening?, others: [Sharpening], save: @escaping (Sharpening) -> Void) {
        self.workoutsModel = workoutsModel
        self.editing = editing
        self.others = others
        self.save = save
        let now = Date()
        latest = now
        _date = State(initialValue: min(editing?.date ?? now, now))
        _hollow = State(initialValue: editing?.hollow)
        _newSkates = State(initialValue: editing?.newSkates ?? false)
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
                        Toggle("New skates", isOn: $newSkates)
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
                        save(Sharpening(date: sharpened, hollow: shownHollow, newSkates: newSkates,
                                        note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                        dismiss()
                    }
                    .disabled(!isLoaded || isDuplicate)
                }
            }
            .onChange(of: day) { _ in picked = nil }
            .task(id: day) {
                let day = day
                let skates = await workoutsModel.skates(since: day)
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

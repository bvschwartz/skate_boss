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
    // when the skates were last sharpened; nil until it's first set
    @State private var lastDate: Date?
    @State private var showingDatePanel = false
    @State private var confirmingJustSharpened = false

    init() {
        #if DEBUG
        if WorkoutsModel.demo {
            _lastDate = State(initialValue: Calendar.current.date(byAdding: .day, value: -24, to: Date()))
            return
        }
        #endif
        if let data = UserDefaults.standard.object(forKey: "savedDate") as? Date {
            _lastDate = State(initialValue: data)
        }
    }

    func formatDate(date: Date) -> String {
        let formatter = DateFormatter()
        let thisYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        formatter.dateFormat = thisYear ? "EEE, MMM d" : "EEE, MMM d, yyyy"
        return formatter.string(from: date)
    }

    var sourceText: String {
        let iceTime = workoutsModel.iceTime
        let source = "Ice time comes from the hockey workouts in Apple Health."
        if lastDate == nil || iceTime.estimated == 0 {
            return source
        }
        let which = iceTime.estimated == iceTime.sessions ? "They have" : "\(iceTime.estimated) of them \(iceTime.estimated == 1 ? "has" : "have")"
        return source + " \(which) no shift times, so half the workout is counted."
    }

    func setSharpened(_ date: Date) {
        lastDate = date
        UserDefaults.standard.set(date, forKey: "savedDate")
        workoutsModel.getWorkouts(since: date)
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
        .sheet(isPresented: $showingDatePanel) {
            SharpenDatePanel(workoutsModel: workoutsModel, savedDate: lastDate, save: setSharpened)
        }
        .alert("Were your skates just sharpened?", isPresented: $confirmingJustSharpened) {
            Button("Cancel", role: .cancel) { }
            Button("Yes, Sharpened") { setSharpened(Date()) }
        } message: {
            Text("Your ice time will go back to 0. It's now \(workoutsModel.iceTime.durationText).")
        }
    }

    var content: some View {
        VStack {
            Text("Skate Boss")
                .font(.largeTitle)
                .bold()
            Image("Skate")
                .resizable()
                .frame(width: 100, height: 100)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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

                    Text(sharpenedText(lastDate))
                        .font(.title3)
                        .padding(.top, 16)
                    Text(formatDate(date: lastDate))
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
                        setSharpened(Date())
                    }
                    else {
                        confirmingJustSharpened = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button(lastDate == nil ? "Pick a Date" : "Change Date") {
                    showingDatePanel = true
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

// A month calendar, and what the count would be. No time of day: it only matters on a day
// with skating, and then the question is whether the sharpening came before or after.
struct SharpenDatePanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    let savedDate: Date?
    let save: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    // before or after skating, once it's tapped (see SharpenDay)
    @State private var picked: Int?
    // the skates since the start of a day; nil skates if Health couldn't say
    @State private var loaded: (day: Date, skates: [Skate]?)?
    // no sharpening in the future
    private let latest: Date

    init(workoutsModel: WorkoutsModel, savedDate: Date?, save: @escaping (Date) -> Void) {
        self.workoutsModel = workoutsModel
        self.savedDate = savedDate
        self.save = save
        let now = Date()
        latest = now
        _date = State(initialValue: min(savedDate ?? now, now))
    }

    private var day: Date { Calendar.current.startOfDay(for: date) }
    // an answer about another day doesn't count
    private var isLoaded: Bool { loaded?.day == day }
    private var skates: [Skate]? { isLoaded ? loaded?.skates : nil }
    private var sharpenDay: SharpenDay { SharpenDay(day: day, skates: skates ?? []) }

    private var savedOnThisDay: Date? {
        savedDate.flatMap { Calendar.current.isDate($0, inSameDayAs: date) ? $0 : nil }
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

    var body: some View {
        NavigationStack {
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
                Section("Since then") {
                    if let skates = skates {
                        let iceTime = IceTime(skates: skates.filter { $0.start >= sharpened })
                        LabeledContent(iceTime.sessionsText, value: iceTime.durationText)
                    }
                    else {
                        Text(isLoaded ? "Couldn't read your workouts" : "Counting…")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Last Sharpened")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(sharpened)
                        dismiss()
                    }
                    .disabled(!isLoaded)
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

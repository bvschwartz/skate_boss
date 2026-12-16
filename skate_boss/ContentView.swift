//
//  ContentView.swift
//  skate_boss
//
//  Created by Bruce Schwartz on 4/10/23.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) var scenePhase
    @ObservedObject var workoutsModel = WorkoutsModel()
    @State private var lastDate: Date?
    @State private var date: Date = Date()
    @State private var showUpdate = false
    @State private var showEdit = true

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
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
        formatter.dateFormat = "EEE, MMM dd 'at' h:mm a"
        let dateString = formatter.string(from: date)
        return dateString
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
                workoutsModel.update(since: self.lastDate)
            }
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
                // there are two area to display
                // 1. Skate time since last sharpening
                // 2. Sharpen time with update
                if let lastDate = self.lastDate {
                    Text("Hockey since last sharpened")
                        .foregroundColor(.secondary)
                    Text(workoutsModel.durationText)
                        .font(.title)
                        .bold()
                    Text(workoutsModel.numWorkouts == 1 ? "1 session" : "\(workoutsModel.numWorkouts) sessions")
                        .font(.title3)

                    let dateString = formatDate(date: lastDate)
                    Text("Sharpened on \(dateString)")
                        .padding()
                }
                else {
                    Text("When were your skates sharpened?")
                        .padding()
                }
                
                if showEdit {
                    Button(action: {
                        showEdit = false
                        date = Date()
                        workoutsModel.getWorkouts(since: lastDate)
                    }) {
                        Text("Edit Sharpen Time")
                    }
                    .buttonStyle(.borderedProminent)
                }
                else {
                    Text("Set the date and time of last sharpening")
                    let now = Date()
                    let calendar = Calendar.current
                    let later = calendar.date(byAdding: .day, value: 1, to: now)!
                    DatePicker("", selection: $date, in: ...later, displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .onChange(of: date, perform: { value in
                            showUpdate = true
                        })
                    HStack {
                        if showUpdate {
                            Button(action: {
                                showUpdate = false
                                showEdit = true
                                lastDate = date
                                workoutsModel.getWorkouts(since: lastDate)
                                UserDefaults.standard.set(date, forKey: "savedDate")
                            }) {
                                Text("Update")

                            }
                            Spacer().frame(width: 50)
                        }
                        Button(action: {
                            showUpdate = false
                            showEdit = true
                        }) {
                            Text("Cancel")
                        }
                    }
                }

                Text("Ice time comes from the hockey workouts in Apple Health.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.top, 24)
            }
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

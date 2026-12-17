//
//  Sessions.swift
//  skate_boss
//
//  Every session, and the pair of skates it counts toward.
//

import SwiftUI

// Only for looking, until Edit is tapped: then tap a session to change its pair. That changes
// no other session, and not the pair being worn.
struct SessionsPanel: View {
    @ObservedObject var workoutsModel: WorkoutsModel
    @ObservedObject var locker: Locker

    private struct Month: Identifiable {
        let id: Date
        var skates: [Skate]
    }

    @Environment(\.dismiss) private var dismiss
    @State private var unlocked = false
    // newest first; nil until they're read
    @State private var months: [Month]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if let months = months {
                    if months.isEmpty {
                        Text("No hockey workouts found.")
                            .foregroundColor(.secondary)
                    }
                    ForEach(months) { month in
                        Section(month.id.formatted(.dateTime.month(.wide).year())) {
                            ForEach(month.skates, id: \.start) { row($0) }
                        }
                    }
                }
                else {
                    Text(failed ? "Couldn't read your workouts" : "Reading your workouts…")
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("All Sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !unlocked {
                        Button("Close") { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(unlocked ? "Done" : "Edit") { withAnimation { unlocked.toggle() } }
                        .disabled(months?.isEmpty ?? true)
                }
            }
            .task {
                let found = await workoutsModel.skates(since: .distantPast)
                if !Task.isCancelled {
                    months = found.map(Self.byMonth)
                    failed = found == nil
                }
            }
        }
    }

    private static func byMonth(_ skates: [Skate]) -> [Month] {
        var months: [Month] = []
        for skate in Skate.unique(skates).sorted(by: { $0.start > $1.start }) {
            let month = Calendar.current.dateInterval(of: .month, for: skate.start)?.start ?? skate.start
            if months.last?.id == month {
                months[months.count - 1].skates.append(skate)
            }
            else {
                months.append(Month(id: month, skates: [skate]))
            }
        }
        return months
    }

    @ViewBuilder
    private func row(_ skate: Skate) -> some View {
        if unlocked {
            Menu {
                Picker("Skates", selection: Binding(get: { locker.worn.pair(for: skate) },
                                                    set: { locker.set(skate, to: $0) })) {
                    ForEach(locker.pairs) { Text($0.name).tag(Optional($0.id)) }
                    Text("Not a Skate").tag(UUID?.none)
                }
            } label: {
                label(skate)
            }
            .accessibilityHint("Changes the skates for this session")
        }
        else {
            label(skate)
        }
    }

    private func label(_ skate: Skate) -> some View {
        let id = locker.worn.pair(for: skate)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(skate.start.formatted(.dateTime.weekday().month().day())), \(skate.start.formatted(date: .omitted, time: .shortened))")
                    .font(.headline)
                    .foregroundColor(id == nil ? .secondary : .primary)
                Text("\(skate.iceText) · \(name(id))")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if unlocked {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.bold())
                    .foregroundColor(Color(.tertiaryLabel))
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }

    private func name(_ id: UUID?) -> String {
        guard let id = id else { return "Not a skate" }
        return locker.pair(id)?.name ?? "Deleted skates"
    }
}

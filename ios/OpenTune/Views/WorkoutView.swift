import SwiftUI

// MARK: - Models

struct WorkoutSet: Codable, Identifiable, Equatable {
    var id = UUID()
    var weight: Double
    var reps: Int
}

struct WorkoutExerciseEntry: Codable, Identifiable {
    var id = UUID()
    var name: String
    var sets: [WorkoutSet] = []
}

struct WorkoutSession: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var entries: [WorkoutExerciseEntry]
}

// MARK: - Store

final class WorkoutStore: ObservableObject {
    @Published var sessions: [WorkoutSession] = []
    private let key = "workout.sessions.v1"

    init() { load() }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: key) else { return }
        if let decoded = try? JSONDecoder().decode([WorkoutSession].self, from: data) {
            sessions = decoded
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(sessions) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func add(_ session: WorkoutSession) {
        sessions.insert(session, at: 0)
        save()
    }

    func delete(at offsets: IndexSet) {
        sessions.remove(atOffsets: offsets)
        save()
    }
}

// MARK: - Root Workout View

struct WorkoutView: View {
    @StateObject private var store = WorkoutStore()
    @State private var showActive = false
    @State private var showCredits = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showActive = true
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Start Workout")
                                .font(.headline)
                            Spacer()
                        }
                    }
                }

                Section("History") {
                    if store.sessions.isEmpty {
                        Text("No workouts yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.sessions) { session in
                            NavigationLink {
                                WorkoutDetailView(session: session)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.date, style: .date)
                                        .font(.headline)
                                    Text(session.date, style: .time)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text("\(session.entries.count) exercise(s)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { store.delete(at: $0) }
                    }
                }

                Section("Credits") {
                    Button("OpenTune workout tab is inspired by GymMane") {
                        showCredits = true
                    }
                    .font(.footnote)
                }
            }
            .navigationTitle("Workout")
            .sheet(isPresented: $showActive) {
                ActiveWorkoutView(store: store)
            }
            .sheet(isPresented: $showCredits) {
                CreditsView()
            }
        }
    }
}

// MARK: - Active Workout

struct ActiveWorkoutView: View {
    let store: WorkoutStore
    @Environment(\.dismiss) private var dismiss

    @State private var entries: [WorkoutExerciseEntry] = []
    @State private var newExercise = ""
    @State private var restChoice = 60
    @State private var restRemaining = 0
    @State private var restRunning = false
    @State private var timer: Timer?

    private let restOptions = [30, 60, 90, 120]

    var body: some View {
        NavigationStack {
            Form {
                Section("Add Exercise") {
                    HStack {
                        TextField("Exercise name", text: $newExercise)
                        Button("Add") {
                            let name = newExercise.trimmingCharacters(in: .whitespaces)
                            guard !name.isEmpty else { return }
                            entries.append(WorkoutExerciseEntry(name: name))
                            newExercise = ""
                        }
                        .disabled(newExercise.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                ForEach($entries) { $entry in
                    Section(entry.name) {
                        ForEach(entry.sets.indices, id: \.self) { i in
                            HStack {
                                Text("Set \(i + 1)")
                                Spacer()
                                TextField("kg", value: $entry.sets[i].weight, format: .number)
                                    .keyboardType(.decimalPad)
                                    .frame(width: 70)
                                TextField("reps", value: $entry.sets[i].reps, format: .number)
                                    .keyboardType(.numberPad)
                                    .frame(width: 60)
                            }
                        }
                        Button {
                            entry.sets.append(WorkoutSet(weight: 0, reps: 0))
                        } label: {
                            Label("Add Set", systemImage: "plus")
                        }
                        if !entry.sets.isEmpty {
                            Button(role: .destructive) {
                                if !entry.sets.isEmpty { entry.sets.removeLast() }
                            } label: {
                                Label("Remove Last Set", systemImage: "minus")
                            }
                        }
                    }
                }

                Section("Rest Timer") {
                    Picker("Rest", selection: $restChoice) {
                        ForEach(restOptions, id: \.self) { Text("\($0)s") }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text(timeString(restRemaining == 0 ? restChoice : restRemaining))
                            .font(.title2.monospacedDigit())
                        Spacer()
                        Button(restRunning ? "Pause" : "Start") {
                            if restRunning {
                                stopTimer()
                            } else {
                                if restRemaining == 0 { restRemaining = restChoice }
                                startTimer()
                            }
                        }
                        Button("Reset") {
                            stopTimer()
                            restRemaining = 0
                        }
                    }
                }
            }
            .navigationTitle("Active Workout")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let session = WorkoutSession(date: Date(), entries: entries)
                        store.add(session)
                        dismiss()
                    }
                    .disabled(entries.isEmpty)
                }
            }
            .onDisappear { stopTimer() }
        }
    }

    private func startTimer() {
        restRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if restRemaining > 1 {
                restRemaining -= 1
            } else {
                restRemaining = 0
                stopTimer()
            }
        }
    }

    private func stopTimer() {
        restRunning = false
        timer?.invalidate()
        timer = nil
    }

    private func timeString(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - Detail

struct WorkoutDetailView: View {
    let session: WorkoutSession

    var body: some View {
        List {
            ForEach(session.entries) { entry in
                Section(entry.name) {
                    ForEach(entry.sets.indices, id: \.self) { i in
                        let set = entry.sets[i]
                        HStack {
                            Text("Set \(i + 1)")
                            Spacer()
                            Text("\(set.weight, specifier: "%.1f") kg")
                            Text("× \(set.reps)")
                        }
                    }
                }
            }
        }
        .navigationTitle(session.date.formatted(date: .abbreviated, time: .shortened))
    }
}

// MARK: - Credits (GymMane, GPL-3.0)

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Credits & Licenses")
                        .font(.title2.bold())
                    Text("Workout logging features are inspired by GymMane by InlitX (https://github.com/InlitX/GymMane), licensed under the GNU General Public License v3.0. This app's workout module is an independent reimplementation in Swift and is distributed under the same GPL-3.0 terms for that portion.")
                        .font(.footnote)
                    Text("YouTube Music features are based on OpenTune (https://github.com/justshivv/Opentune), GPL-3.0.")
                        .font(.footnote)
                }
                .padding()
            }
            .navigationTitle("Credits")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

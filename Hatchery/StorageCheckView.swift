import SwiftUI
import HatcheryStore

/// A plain screen for milestone 2, to see the storage working on a phone: add a task,
/// tick it, swipe it away, and watch the counts. It goes when the Day tab arrives in
/// milestone 3 — nothing about how it looks is meant to last.
struct StorageCheckView: View {
    let snapshot: Snapshot
    let ledger: Ledger

    @State private var newTask = ""
    @State private var problem: String?

    private var today: DateKey { Dates.key(for: .now) }

    var body: some View {
        let log = snapshot.log(today: today)
        let tasks = log.tasks(on: today)
        let total = log.completedTotal

        NavigationStack {
            List {
                Section {
                    ForEach(tasks) { task in
                        Button {
                            attempt { try ledger.setDone(!log.isDone(today, task.id), task: task.id, on: today) }
                        } label: {
                            Label(task.name, systemImage: log.isDone(today, task.id) ? "checkmark.circle.fill" : "circle")
                        }
                        .deleteDisabled(task.isRecurring)
                    }
                    .onDelete { offsets in
                        attempt { for i in offsets where !tasks[i].isRecurring { try ledger.deleteTask(tasks[i].id) } }
                    }
                    HStack {
                        TextField("New task", text: $newTask)
                            .onSubmit(add)
                        Button("Add", action: add)
                            .disabled(newTask.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text(today)
                }

                Section("Saved") {
                    LabeledContent("Days with anything on them", value: "\(snapshot.days.count)")
                    LabeledContent("Tasks done, ever", value: "\(total)")
                    LabeledContent("Stars", value: "\(snapshot.game.stars(total: total).balance)")
                }

                if let problem {
                    Section("Not saved") { Text(problem).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Hatchery")
        }
    }

    private func add() {
        let name = newTask.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        attempt {
            try ledger.save(OneOffTask(id: UUID().uuidString, name: name), on: today)
            newTask = ""
        }
    }

    private func attempt(_ change: () throws -> Void) {
        do {
            try change()
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}

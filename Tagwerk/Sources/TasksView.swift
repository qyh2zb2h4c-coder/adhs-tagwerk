import SwiftUI

struct TasksView: View {
    @Environment(Store.self) private var store
    @State private var showAdd = false
    @State private var selected: TaskItem? = nil
    @State private var energyFilter: Energy? = nil

    private func filtered(_ list: [TaskItem]) -> [TaskItem] {
        guard let energyFilter else { return list }
        return list.filter { $0.energy.rawValue <= energyFilter.rawValue }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        energyFilterBar
                        section(title: "Heute", symbol: "sun.max.fill", tasks: filtered(store.todayTasks),
                                empty: "Nichts für heute. Zieh etwas aus „Irgendwann“ hoch oder genieß den Tag.")
                        section(title: "Demnächst", symbol: "calendar", tasks: filtered(store.upcomingTasks), empty: nil)
                        section(title: "Irgendwann / Gedankenparkplatz", symbol: "tray.full.fill", tasks: filtered(store.somedayTasks),
                                empty: "Hier landet alles, was dir durch den Kopf geht – ohne Druck.")
                        Color.clear.frame(height: 80)
                    }
                    .padding(.horizontal)
                }
                Button {
                    Haptics.tap()
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                        .background(Theme.heroGradient, in: Circle())
                        .shadow(color: Theme.violet.opacity(0.45), radius: 12, y: 6)
                }
                .padding(20)
            }
            .navigationTitle("Aufgaben")
            .sheet(isPresented: $showAdd) { TaskEditorView(task: TaskItem(title: ""), isNew: true) }
            .sheet(item: $selected) { t in TaskDetailView(taskID: t.id) }
        }
    }

    private var energyFilterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Was passt zu meiner Energie?")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(text: "Alle", selected: energyFilter == nil) { energyFilter = nil }
                    ForEach(Energy.allCases) { e in
                        Chip(text: e.title, symbol: e.symbol, selected: energyFilter == e, tint: Theme.mint) {
                            energyFilter = (energyFilter == e) ? nil : e
                        }
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func section(title: String, symbol: String, tasks: [TaskItem], empty: String?) -> some View {
        if !tasks.isEmpty || empty != nil {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: title, symbol: symbol, trailing: tasks.isEmpty ? nil : "\(tasks.count)")
                if tasks.isEmpty, let empty {
                    Text(empty)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                } else {
                    ForEach(tasks) { t in
                        TaskRow(task: t) { selected = t }
                            .contextMenu {
                                if store.isForToday(t) {
                                    Button("Auf morgen", systemImage: "arrow.uturn.right") { store.postpone(t.id) }
                                } else {
                                    Button("Für heute einplanen", systemImage: "sun.max") { store.moveToToday(t.id) }
                                }
                                Button("Erledigt", systemImage: "checkmark") { store.complete(t.id) }
                                Button("Löschen", systemImage: "trash", role: .destructive) { store.delete(t.id) }
                            }
                    }
                }
            }
        }
    }
}

// MARK: - Zeile

struct TaskRow: View {
    @Environment(Store.self) private var store
    let task: TaskItem
    var onTap: () -> Void

    @State private var checking = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                checking = true
                Haptics.success()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    store.complete(task.id)
                    checking = false
                }
            } label: {
                ZStack {
                    Circle()
                        .stroke(task.priority.color, lineWidth: 2.5)
                        .frame(width: 28, height: 28)
                    if checking {
                        Circle().fill(task.priority.color).frame(width: 28, height: 28)
                        Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                    }
                }
                .scaleEffect(checking ? 1.2 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: checking)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if !task.emoji.isEmpty { Text(task.emoji) }
                    Text(task.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(2)
                }
                HStack(spacing: 10) {
                    Label(task.priority.short, systemImage: task.priority.symbol)
                        .foregroundStyle(task.priority.color)
                    Label("\(task.estimateMinutes)′", systemImage: "clock")
                    Image(systemName: task.energy.symbol)
                    if !task.steps.isEmpty {
                        Label("\(task.steps.filter(\.done).count)/\(task.steps.count)", systemImage: "list.bullet")
                    }
                    if let due = task.due {
                        Label(due.formatted(.relative(presentation: .named)), systemImage: "calendar")
                            .foregroundStyle(due < Date() ? Theme.coral : .secondary)
                    }
                    if task.remindAt != nil {
                        Image(systemName: "bell.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .card(padding: 14)
    }
}

// MARK: - Schnell notieren (Brain Dump)

struct QuickAddSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var forToday = true
    @State private var priority: Priority = .should
    @State private var added: [String] = []
    @State private var showFull = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Raus aus dem Kopf 🧠")
                    .font(.title2.bold())
                Text("Schreib einfach los. Details kannst du später ergänzen – oder nie.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("Was willst du nicht vergessen?", text: $text, axis: .vertical)
                    .font(.title3)
                    .padding(14)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(addCurrent)

                HStack(spacing: 8) {
                    Chip(text: "Heute", symbol: "sun.max.fill", selected: forToday) { forToday = true }
                    Chip(text: "Irgendwann", symbol: "tray.fill", selected: !forToday) { forToday = false }
                }
                HStack(spacing: 8) {
                    ForEach(Priority.allCases) { p in
                        Chip(text: p.short, symbol: p.symbol, selected: priority == p, tint: p.color) { priority = p }
                    }
                }

                Button(action: addCurrent) {
                    Label("Notieren", systemImage: "plus.circle.fill")
                }
                .buttonStyle(BigButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)

                if !added.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notiert:").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        ForEach(added, id: \.self) { a in
                            Label(a, systemImage: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(Theme.mint)
                        }
                    }
                }
                Spacer()
            }
            .padding()
            .background(AppBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func addCurrent() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var task = TaskItem(title: t)
        task.isToday = forToday
        task.priority = priority
        store.add(task)
        store.data.stats.xp += 1
        Haptics.success()
        withAnimation { added.insert(t, at: 0) }
        text = ""
        focused = true
    }
}

import SwiftUI

@main
struct TagwerkApp: App {
    @State private var store: Store
    @Environment(\.scenePhase) private var scenePhase

    init() {
        _store = State(initialValue: Store.shared)
        NotificationManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.violet)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                store.save()
            }
            if phase == .active {
                store.focus.tick(store: store)
            }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab: AppTab = .today
    @State private var routineToRun: Routine? = nil

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if store.data.settings.onboarded {
                mainTabs
            } else {
                OnboardingView()
            }
        }
        .overlay(alignment: .top) { CelebrationToast() }
        .overlay { ConfettiView(trigger: store.confettiTrigger).allowsHitTesting(false) }
        .onReceive(ticker) { _ in
            if store.focus.isActive { store.focus.tick(store: store) }
        }
        .onChange(of: store.pendingTab) { _, newValue in
            if let newValue {
                tab = newValue
                store.pendingTab = nil
            }
        }
        .onChange(of: store.pendingRoutineID) { _, newValue in
            if let id = newValue {
                routineToRun = store.data.routines.first(where: { $0.id == id })
                store.pendingRoutineID = nil
            }
        }
        .fullScreenCover(item: $routineToRun) { routine in
            RoutineRunView(routine: routine)
        }
    }

    private var mainTabs: some View {
        TabView(selection: $tab) {
            TodayView(tab: $tab)
                .tabItem { Label("Heute", systemImage: "sun.max.fill") }
                .tag(AppTab.today)
            TasksView()
                .tabItem { Label("Aufgaben", systemImage: "checklist") }
                .tag(AppTab.tasks)
            RoutinesView()
                .tabItem { Label("Routinen", systemImage: "arrow.triangle.2.circlepath") }
                .tag(AppTab.routines)
            FocusView()
                .tabItem { Label("Fokus", systemImage: "timer") }
                .tag(AppTab.focus)
            ProgressScreen()
                .tabItem { Label("Ich", systemImage: "person.crop.circle.fill") }
                .tag(AppTab.progress)
        }
    }
}

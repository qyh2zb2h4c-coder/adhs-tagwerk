import SwiftUI

enum PlanningKind: String, Identifiable {
    case morning, evening
    var id: String { rawValue }
}

@main
struct TagwerkApp: App {
    @State private var store = Store.shared

    @MainActor static func backgroundRefresh() async {
        Store.shared.now = Date()
        await Store.shared.refreshTravel()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(TW.orange)
                .preferredColorScheme(.light)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await TagwerkApp.backgroundRefresh()
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var askedThisOpen = false
    @State private var showStall = false
    private let ticker = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.tab) {
            TodayView()
                .tabItem { Label("Heute", systemImage: "house.fill") }
                .tag(AppTab.heute)
            PlanView()
                .tabItem { Label("Plan", systemImage: "calendar") }
                .tag(AppTab.plan)
            KopfView()
                .tabItem { Label("Kopf", systemImage: "plus.bubble.fill") }
                .tag(AppTab.kopf)
            MachenView()
                .tabItem { Label("Machen", systemImage: "checkmark.circle.fill") }
                .tag(AppTab.machen)
            IchView()
                .tabItem { Label("Ich", systemImage: "person.fill") }
                .tag(AppTab.ich)
        }
        .fullScreenCover(item: $store.planning) { kind in
            switch kind {
            case .morning: MorningPlanningView()
            case .evening: EveningPlanningView()
            }
        }
        .sheet(isPresented: $store.showReset) { ResetView() }
        .sheet(isPresented: $store.showAufbruch) { AufbruchView() }
        .sheet(isPresented: $store.showPhase) { PhaseView() }
        .sheet(isPresented: $showStall) { StallSheet().presentationDetents([.medium]) }
        .onAppear {
            Task { _ = await Notify.requestPermission() }
            activate()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: activate()
            case .background: askedThisOpen = false
            default: break
            }
        }
        .onReceive(ticker) { _ in
            store.now = Date()
            if store.isStalled && !showStall && store.planning == nil { showStall = true }
        }
    }

    /// Pflicht-Planung: erscheint bei jedem Öffnen wieder, bis sie erledigt ist.
    private func activate() {
        store.now = Date()
        store.rollOver()
        store.calendarVersion += 1
        store.refreshNotifications()
        Task { await store.refreshTravel() }
        ClockiSync.shared.run()
        if store.isStalled { showStall = true }
        guard !askedThisOpen, store.planning == nil else { return }
        askedThisOpen = true
        let hour = Calendar.german.component(.hour, from: store.now)
        let log = store.log(store.today)
        if hour >= store.settings.eveningHour && !log.eveningDone {
            store.planning = .evening
        } else if hour >= 4 && !log.morningDone {
            store.planning = .morning
        }
    }
}

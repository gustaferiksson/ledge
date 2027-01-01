import Foundation
import Observation

@MainActor @Observable
final class AppSettings {
    static let shared: AppSettings = {
        #if DEBUG
        if SettingsSnapshot.output != nil {
            let suite = "dev.gustaf.Ledge.snapshot"
            UserDefaults.standard.removePersistentDomain(forName: suite)
            return AppSettings(store: UserDefaults(suiteName: suite) ?? .standard)
        }
        #endif
        return AppSettings(store: .standard)
    }()

    @ObservationIgnored private let store: UserDefaults

    var showAtTop: Bool { didSet { store.set(showAtTop, forKey: "showAtTop") } }
    var showByDock: Bool { didSet { store.set(showByDock, forKey: "showByDock") } }
    var daysUntilTrash: Int { didSet { store.set(daysUntilTrash, forKey: "daysUntilTrash") } }

    init(store: UserDefaults) {
        store.register(defaults: ["showAtTop": true, "showByDock": true, "daysUntilTrash": 7])
        self.store = store
        showAtTop = store.bool(forKey: "showAtTop")
        showByDock = store.bool(forKey: "showByDock")
        daysUntilTrash = store.integer(forKey: "daysUntilTrash")
    }
}

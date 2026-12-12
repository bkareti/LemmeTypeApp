import Domain
import Foundation
import Support
import Testing

/// Issue #189: Settings › Default tone between launches.
struct DefaultTonePreferenceTests {
    @Test func theDefaultToneIsStoredAndAnUnknownValueIsUnset() throws {
        let name = "LemmeTypeTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = UserDefaultsPreferences(defaults: defaults)
        #expect(preferences.defaultTone == nil)
        preferences.defaultTone = .formal
        #expect(UserDefaultsPreferences(defaults: defaults).defaultTone == .formal)
        defaults.set("shouting", forKey: "defaultTone")
        #expect(preferences.defaultTone == nil)
    }
}

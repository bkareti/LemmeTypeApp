import Domain
import Foundation
import Synchronization

/// The Cloud speech languages the gateway serves right now (E12-S7). The gateway's routes decide;
/// the app only narrows the answer to the languages it can name (``SpokenLanguages/cloudCandidates``).
///
/// Read synchronously by ``GatewaySpeechProvider/supportedLanguages`` and written by
/// ``GatewayService`` each time it reads the gateway's capabilities. Until the gateway has answered
/// once, the list is Telugu: what version 1.0 shipped with.
public final class GatewayLanguages: Sendable {
    /// Before any answer: the language every gateway since 1.0 serves.
    public static let initial = [SpokenLanguages.telugu.code]

    private let store: any CloudLanguageStoring
    private let current: Mutex<[String]>

    public init(store: any CloudLanguageStoring) {
        self.store = store
        current = Mutex(Self.known(store.cloudLanguages ?? Self.initial))
    }

    /// The languages to offer, in the gateway's order. ``SpokenLanguages/automatic`` is never one of them.
    public var languages: [String] {
        current.withLock { $0.filter { !SpokenLanguages.isAutomatic($0) } }
    }

    /// The gateway lists `auto`: it works out the spoken language itself (E12-S8).
    public var detectsLanguage: Bool {
        current.withLock { $0.contains(SpokenLanguages.automatic) }
    }

    /// Records a new answer from the gateway. `true` when the list changed.
    @discardableResult
    public func update(_ answer: [String]) -> Bool {
        let languages = Self.known(answer)
        let changed = current.withLock { current -> Bool in
            guard current != languages else { return false }
            current = languages
            return true
        }
        if changed || store.cloudLanguages == nil { store.cloudLanguages = languages }
        return changed
    }

    /// Lowercase codes the app can name, each once, plus `auto` when the gateway detects the language.
    /// A language the app does not know is left out: it has no name to show, and no row in
    /// ``LanguageSupportMatrix``.
    static func known(_ codes: [String]) -> [String] {
        var seen: [String] = []
        for code in codes.map(SpokenLanguages.code(of:))
        where SpokenLanguages.isCloudCandidate(code) || SpokenLanguages.isAutomatic(code) {
            if !seen.contains(code) { seen.append(code) }
        }
        return seen
    }
}

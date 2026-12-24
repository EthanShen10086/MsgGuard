import FilterEngine
import Foundation
import MailKit
import SharedModels

/// macOS Mail.app extension — classifies messages with HybridFilterEngine (subject + full body).
final class MailExtensionHandler: NSObject, MEExtension, MEMessageActionHandler {
    func handlerForMessageActions() -> MEMessageActionHandler { self }

    func decideAction(for message: MEMessage, completionHandler: @escaping (MEMessageActionDecision?) -> Void) {
        if message.rawData == nil {
            completionHandler(MEMessageActionDecision.invokeAgainWithBody)
            return
        }

        let config = SyncConfigLoader.loadConfig()
        var engine = HybridFilterEngine()
        if let bayes = SyncConfigLoader.loadBayesModel() {
            engine.loadBayesModel(from: bayes)
        }
        if let coreURL = SyncConfigLoader.coreMLModelURL(),
           FileManager.default.fileExists(atPath: coreURL.path) {
            try? engine.loadCoreML(from: coreURL)
        }

        let subject = message.subject
        let sender = message.fromAddress.addressString
        let bodyText = MailRFC822Parser.plainText(from: message.rawData) ?? ""
        let combined = [subject, bodyText].filter { !$0.isEmpty }.joined(separator: "\n")

        let result = engine.classify(sender: sender, body: combined, config: config)
        // Any completed classification proves the extension is enabled in Mail.
        ExtensionActivity.recordMailExtensionActivity()
        guard result.shouldFilter else {
            completionHandler(nil)
            return
        }
        // Count handled spam in the shared stats snapshot (shown by the host app).
        SyncConfigLoader.saveStatsIncrement(category: result.category)

        let policy = MailSpamActionPolicy.load()
        completionHandler(MEMessageActionDecision.action(Self.messageAction(for: policy)))
    }

    /// Maps the user-configurable spam handling policy to a MailKit action.
    static func messageAction(for policy: MailSpamActionPolicy) -> MEMessageAction {
        switch policy {
        case .flag:
            return MEMessageAction.flag(.red)
        case .moveToJunk:
            return MEMessageAction.moveToJunk
        case .moveToTrash:
            return MEMessageAction.moveToTrash
        }
    }
}

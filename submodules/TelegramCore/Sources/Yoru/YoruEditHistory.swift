import Foundation
import Postbox
import YoruSettings

private let yoruMaxEditHistoryEntries = 50

func yoruMessageWithEditHistory(accountPeerId: PeerId, previous: Message, updated: StoreMessage) -> StoreMessage {
    YoruPluginHooks.shared.edited(previous: previous, updated: updated)
    let exclusion = yoruSavingExclusion(peerId: previous.id.peerId)
    if exclusion == .never {
        return updated
    }
    if exclusion == .default && (!YoruSaveSettings.shared.saveMessagesHistory || (!YoruSaveSettings.shared.saveForBots && yoruIsBotDialog(previous))) {
        return updated
    }
    let previousEntities = previous.textEntitiesAttribute?.entities ?? []
    let updatedEntities = (updated.attributes.first(where: { $0 is TextEntitiesMessageAttribute }) as? TextEntitiesMessageAttribute)?.entities ?? []
    if previous.text == updated.text && previousEntities == updatedEntities {
        return updated
    }
    let previousEditDate = (previous.attributes.first(where: { $0 is EditedMessageAttribute }) as? EditedMessageAttribute)?.date
    var entries = previous.yoruEditHistory
    let entry = YoruEditHistoryMessageAttribute.Entry(date: previousEditDate ?? previous.timestamp, text: previous.text, entities: previousEntities)
    entries.append(entry)
    YoruSyncEngine.edited(accountPeerId: accountPeerId, messageId: previous.id, entry: entry)
    if entries.count > yoruMaxEditHistoryEntries {
        entries.removeFirst(entries.count - yoruMaxEditHistoryEntries)
    }
    var attributes = updated.attributes.filter { !($0 is YoruEditHistoryMessageAttribute) }
    attributes.append(YoruEditHistoryMessageAttribute(entries: entries))
    return updated.withUpdatedAttributes(attributes)
}

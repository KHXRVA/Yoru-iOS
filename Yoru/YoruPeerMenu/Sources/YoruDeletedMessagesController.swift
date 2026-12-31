import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import YoruSettings

public func yoruDeletedMessagesController(context: AccountContext, peerId: EnginePeer.Id, lang: String) -> ViewController {
    let contents = YoruDeletedChatContents(context: context, peerId: peerId, title: yoruText("peer.deleted", lang), emptyText: yoruText("peer.deleted.empty", lang))
    return context.sharedContext.makeChatController(context: context, chatLocation: .customChatContents, subject: .customChatContents(contents: contents), botStart: nil, mode: .standard(.default), params: nil)
}

private final class YoruDeletedChatContents: ChatCustomContentsProtocol, YoruTitledChatContents {
    let yoruTitle: String
    let yoruEmptyText: String

    private let context: AccountContext
    private let peerId: EnginePeer.Id

    var kind: ChatCustomContentsKind {
        return .hashTagSearch(publicPosts: false)
    }

    var messageLimit: Int? {
        return nil
    }

    var hashtagSearchResultsUpdate: ((SearchMessagesResult, SearchMessagesState)) -> Void = { _ in }

    init(context: AccountContext, peerId: EnginePeer.Id, title: String, emptyText: String) {
        self.context = context
        self.peerId = peerId
        self.yoruTitle = title
        self.yoruEmptyText = emptyText
    }

    var historyView: Signal<(EngineRawMessageHistoryView, EngineViewUpdateType), NoError> {
        let isUpdate = Atomic<Bool>(value: false)
        return yoruDeletedMessages(account: self.context.account, peerId: self.peerId)
        |> map { messages -> (EngineRawMessageHistoryView, EngineViewUpdateType) in
            let entries = messages.map { message in
                return EngineRawMessageHistoryEntry(message: message, isRead: true, location: nil, monthLocation: nil, attributes: EngineRawMutableMessageHistoryEntryAttributes(authorIsContact: false))
            }
            let view = EngineRawMessageHistoryView(tag: nil, namespaces: .just(Set([Namespaces.Message.Cloud])), entries: entries, holeEarlier: false, holeLater: false, isLoading: false)
            return (view, isUpdate.swap(true) ? .Generic : .Initial)
        }
    }

    func enqueueMessages(messages: [EnqueueMessage]) {
    }

    func deleteMessages(ids: [EngineMessage.Id]) {
        let _ = self.context.engine.messages.deleteMessagesInteractively(messageIds: ids, type: .forLocalPeer).start()
    }

    func editMessage(id: EngineMessage.Id, text: String, media: RequestEditMessageMedia, entities: TextEntitiesMessageAttribute?, webpagePreviewAttribute: WebpagePreviewMessageAttribute?, disableUrlPreview: Bool) {
    }

    func quickReplyUpdateShortcut(value: String) {
    }

    func businessLinkUpdate(message: String, entities: [MessageTextEntity], title: String?) {
    }

    func loadMore() {
    }

    func hashtagSearchUpdate(query: String) {
    }
}

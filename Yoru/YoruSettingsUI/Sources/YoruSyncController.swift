import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import TextFormat
import AccountContext
import QrCodeUI
import PresentationDataUtils
import UndoUI
import LocalizedPeerData
import YoruSettings
import YoruSync

private let yoruSyncSizes = [0, 200, 50, 10, -1]

func yoruSyncController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("sync", $0) }, observes: [YoruSyncEngine.didChangeNotification], rows: { rows in
        guard let engine = YoruSyncEngine.current(accountPeerId: context.account.peerId) else {
            return
        }
        rows.remote(.sync)
        let status = engine.status
        if let keyText = status.keyText {
            yoruSyncConnectedRows(context: context, rows: rows, engine: engine, status: status, keyText: keyText)
        } else {
            yoruSyncStartRows(context: context, rows: rows, engine: engine)
        }
    })
}

private func yoruSyncStartRows(context: AccountContext, rows: YoruRows, engine: YoruSyncEngine) {
    let page = rows.page
    let warn: (@escaping () -> Void) -> Void = { action in
        page.confirm(yoruText("sync.warning", page.lang), actionTitle: yoruText("sync.warning.action", page.lang), isDestructive: false, action: action)
    }
    let connect: (String) -> Void = { text in
        if !engine.connect(keyText: text, megabytes: 0) {
            page.alert(yoruText("sync.error.key", page.lang))
        }
    }
    rows.group()
    rows.notice("sync.about")
    rows.group("sync.first")
    rows.button("sync.create") {
        warn {
            yoruSyncCreateChannel(context: context, page: page, connect: connect)
        }
    }
    rows.button("sync.choose") {
        warn {
            yoruSyncChooseChannel(context: context, page: page, connect: connect)
        }
    }
    rows.notice("sync.first.note")
    rows.group("sync.next")
    rows.button("sync.scan") {
        warn {
            let scanner = QrCodeScanScreen(context: context, subject: .customValidated(info: yoruText("sync.scan.info", page.lang), validate: { YoruSyncKey(text: $0) != nil }))
            scanner.completion = { [weak scanner] text in
                if let text {
                    scanner?.dismissAnimated()
                    connect(text)
                }
            }
            page.push(scanner)
        }
    }
    rows.button("sync.paste") {
        let text = UIPasteboard.general.string ?? ""
        guard YoruSyncKey(text: text) != nil else {
            page.alert(yoruText("sync.error.key", page.lang))
            return
        }
        warn {
            connect(text)
        }
    }
    rows.notice("sync.next.note")
    rows.group()
    rows.notice("sync.warning")
}

private func yoruSyncConnectedRows(context: AccountContext, rows: YoruRows, engine: YoruSyncEngine, status: YoruSyncStatus, keyText: String) {
    let page = rows.page
    rows.group()
    rows.toggle("sync.enabled", status.isOn) { engine.setOn($0) }
    if status.isOn {
        switch status.problem {
        case .channelUnavailable:
            rows.notice("sync.state.channelUnavailable")
        case .unreadable:
            rows.notice("sync.state.unreadable")
        case nil:
            if let lastSync = status.lastSync {
                let time = stringForMessageTimestamp(timestamp: lastSync, dateTimeFormat: rows.presentationData.dateTimeFormat)
                rows.note(rows.text("sync.state.ok").replacingOccurrences(of: "{time}", with: time).replacingOccurrences(of: "{count}", with: "\(status.receivedCount)").replacingOccurrences(of: "{waiting}", with: "\(status.waitingCount)"))
            } else {
                rows.notice("sync.state.start")
            }
        }
        rows.group()
        rows.button("sync.now") { engine.syncNow() }
        rows.group("sync.media")
        let titles = yoruSyncSizes.map { size -> String in
            switch size {
            case 0:
                return rows.text("sync.media.all")
            case -1:
                return rows.text("sync.media.none")
            default:
                return rows.text("sync.media.size").replacingOccurrences(of: "{size}", with: "\(size)")
            }
        }
        rows.choice("sync.media", titles: titles, selected: yoruSyncSizes.firstIndex(of: status.megabytes) ?? 0) { engine.setMegabytes(yoruSyncSizes[$0]) }
        rows.notice("sync.media.note")
        rows.group("sync.devices")
        for (index, device) in status.devices.enumerated() {
            let label = device.isCurrent ? rows.text("sync.device.this") : stringForDate(timestamp: device.time, strings: rows.presentationData.strings)
            rows.link(id: "device\(index)", title: device.name, label: label) {}
        }
    }
    rows.group()
    rows.button("sync.key") {
        page.viewController?.present(QrCodeScreen(context: context, subject: .address(title: yoruText("sync", page.lang), value: keyText, icon: "YoruBadge", copyTitle: yoruText("sync.key.copy", page.lang), copiedText: yoruText("sync.key.copied", page.lang))), in: .window(.root))
    }
    if let channelId = status.channelId {
        rows.button("sync.channel") {
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: channelId))
            |> deliverOnMainQueue).start(next: { peer in
                guard let peer, let navigationController = page.viewController?.navigationController as? NavigationController else {
                    return
                }
                context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
            })
        }
    }
    rows.notice("sync.key.note")
    rows.group()
    rows.button("sync.off", destructive: true) {
        page.confirm(yoruText("sync.off.text", page.lang), actionTitle: yoruText("sync.off.action", page.lang)) {
            engine.disconnect()
        }
    }
    rows.notice("sync.warning")
}

public func yoruOpenSyncKey(sharedContext: SharedAccountContext, contexts: [AccountContext], text: String) {
    let presentationData = sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    let show: (String, [TextAlertAction]) -> Void = { text, actions in
        sharedContext.presentGlobalController(textAlertController(sharedContext: sharedContext, title: nil, text: text, actions: actions), nil)
    }
    let tell: (String) -> Void = { text in
        show(text, [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})])
    }
    let ask: (String, String, Bool, @escaping () -> Void) -> Void = { text, actionTitle, isDestructive, action in
        show(text, [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: isDestructive ? .destructiveAction : .defaultAction, title: actionTitle, action: action),
        ])
    }
    if let text = YoruRemote.shared.offText(.sync, lang: lang) {
        tell(text)
        return
    }
    guard let key = YoruSyncKey(text: text), let context = contexts.first(where: { $0.account.peerId.id._internalGetInt64Value() == key.accountId }), let engine = YoruSyncEngine.current(accountPeerId: context.account.peerId) else {
        tell(yoruText("sync.error.key", lang))
        return
    }
    let connect: () -> Void = {
        if engine.connect(keyText: key.text, megabytes: 0) {
            sharedContext.presentGlobalController(UndoOverlayController(presentationData: presentationData, content: .succeed(text: yoruText("sync.link.done", lang), timeout: nil, customUndoText: nil), action: { _ in return false }), nil)
        } else {
            tell(yoruText("sync.error.key", lang))
        }
    }
    if engine.status.keyText == key.text {
        tell(yoruText("sync.link.same", lang))
        return
    }
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
    |> deliverOnMainQueue).start(next: { peer in
        let question = yoruText("sync.link", lang).replacingOccurrences(of: "{name}", with: peer?.compactDisplayTitle ?? "")
        ask(question + "\n\n" + yoruText("sync.warning", lang), yoruText("sync.link.action", lang), false, {
            guard let current = engine.status.keyText else {
                connect()
                return
            }
            if current == key.text {
                tell(yoruText("sync.link.same", lang))
                return
            }
            ask(yoruText("sync.link.other", lang), yoruText("sync.link.replace", lang), true, {
                engine.disconnect()
                connect()
            })
        })
    })
}

private func yoruSyncConnect(context: AccountContext, channel: EnginePeer, connect: (String) -> Void) {
    guard case let .channel(value) = channel, let accessHash = value.accessHash?.value else {
        return
    }
    let key = YoruSyncKey(accountId: context.account.peerId.id._internalGetInt64Value(), channelId: channel.id.id._internalGetInt64Value(), accessHash: accessHash)
    connect(key.text)
}

private func yoruSyncCreateChannel(context: AccountContext, page: YoruPage, connect: @escaping (String) -> Void) {
    let _ = (context.engine.peers.createChannel(title: "Yoru Sync", description: yoruText("sync.channel.about", page.lang))
    |> deliverOnMainQueue).start(next: { peerId in
        let _ = context.engine.peers.updatePeerMuteSetting(peerId: peerId, threadId: nil, muteInterval: Int32.max).start()
        let _ = context.engine.peers.updatePeersGroupIdInteractively(peerIds: [peerId], groupId: .archive).start()
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { peer in
            if let peer {
                yoruSyncConnect(context: context, channel: peer, connect: connect)
            }
        })
    }, error: { _ in
        page.alert(yoruText("sync.error.create", page.lang))
    })
}

private func yoruSyncChooseChannel(context: AccountContext, page: YoruPage, connect: @escaping (String) -> Void) {
    let controller = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.onlyChannels, .onlyManageable, .excludeDisabled], hasContactSelector: false, hasGlobalSearch: false, title: yoruText("sync.choose", page.lang)))
    controller.peerSelected = { [weak controller] peer, _ in
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peer.id))
        |> deliverOnMainQueue).start(next: { count in
            controller?.dismiss()
            guard case let .channel(channel) = peer, case .broadcast = channel.info, channel.flags.contains(.isCreator), channel.addressName == nil, (count ?? 1) <= 1 else {
                page.alert(yoruText("sync.error.channel", page.lang))
                return
            }
            yoruSyncConnect(context: context, channel: peer, connect: connect)
        })
    }
    page.push(controller)
}

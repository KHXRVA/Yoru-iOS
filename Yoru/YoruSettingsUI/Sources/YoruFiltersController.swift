import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import YoruSettings

public func yoruDialogId(_ peerId: EnginePeer.Id) -> Int64 {
    let value = peerId.id._internalGetInt64Value()
    return peerId.namespace == Namespaces.Peer.CloudUser ? value : -value
}

public func yoruFiltersController(context: AccountContext, dialogId: Int64? = nil) -> ViewController {
    return yoruPageController(context: context, title: { yoruText(dialogId == nil ? "filters" : "filters.chat", $0) }, rows: { rows in
        let page = rows.page
        let filters = YoruFilters.shared
        let refilter = { filters.notify() }
        let enabled = YoruFlag.filtersEnabled.isOn
        let openFilter: (YoruFilter, Bool) -> Void = { [weak page] filter, isNew in
            page?.push(yoruFilterEditController(context: context, filter: filter, isNew: isNew, saved: {
                page?.refresh()
            }))
        }
        rows.group()
        rows.flag(.filtersEnabled, changed: refilter)
        if dialogId == nil {
            rows.flag(.filtersInChats, enabled: enabled, changed: refilter)
            rows.flag(.hideFromBlocked, enabled: enabled, changed: refilter)
            rows.notice("filters.note")
            rows.group()
            rows.flag(.hideJoinMessages, changed: refilter)
            rows.link("filters.shadow", label: "\(filters.shadowBannedIds.count)") { page.push(yoruShadowBanController(context: context)) }
        }
        if let dialogId {
            rows.group("filters.own")
            for filter in filters.list(dialogId: dialogId) {
                rows.link(id: filter.id, title: filter.text, label: filter.enabled ? "" : rows.text("filters.off")) { openFilter(filter, false) }
            }
            rows.button("filters.add") { openFilter(YoruFilter(dialogId: dialogId), true) }
            let shared = filters.list(dialogId: nil)
            if !shared.isEmpty {
                rows.group("filters.sharedHere")
                for filter in shared {
                    rows.toggle(id: filter.id, title: filter.text, !filters.isExcluded(filterId: filter.id, dialogId: dialogId)) { value in
                        filters.setExcluded(!value, filterId: filter.id, dialogId: dialogId)
                    }
                }
            }
        } else {
            rows.group("filters.shared")
            for filter in filters.list(dialogId: nil) {
                rows.link(id: filter.id, title: filter.text, label: filter.enabled ? "" : rows.text("filters.off")) { openFilter(filter, false) }
            }
            rows.button("filters.add") { openFilter(YoruFilter(), true) }
            rows.group("filters.transfer")
            rows.button("filters.import") {
                let lang = page.lang
                guard let text = UIPasteboard.general.string, let count = filters.importText(text) else {
                    page.alert(yoruText("filters.import.failed", lang))
                    return
                }
                page.alert("\(yoruText("filters.import.done", lang)) \(count)")
                page.refresh()
            }
            rows.button("filters.export") {
                if let text = filters.exportText() {
                    UIPasteboard.general.string = text
                    page.alert(yoruText("filters.export.done", page.lang))
                }
            }
            rows.notice("filters.transfer.note")
        }
    })
}

public func yoruFilterEditController(context: AccountContext, filter: YoruFilter, isNew: Bool, saved: @escaping () -> Void = {}) -> ViewController {
    var filter = filter
    return yoruPageController(context: context, title: { yoruText(isNew ? "filters.new" : "filters.edit", $0) }, done: { page in
        if !filter.isValid {
            page.alert(yoruText("filters.invalid", page.lang))
            return
        }
        YoruFilters.shared.save(filter)
        saved()
        page.close()
    }, rows: { rows in
        let page = rows.page
        rows.group()
        rows.multiline(filter.text, placeholder: "filters.placeholder") { filter.text = $0 }
        rows.notice("filters.edit.note")
        rows.group()
        rows.toggle("filters.enabled", filter.enabled) { filter.enabled = $0 }
        rows.toggle("filters.caseInsensitive", filter.caseInsensitive) { filter.caseInsensitive = $0 }
        rows.toggle("filters.reversed", filter.reversed) { filter.reversed = $0 }
        rows.notice("filters.reversed.note")
        if !isNew {
            rows.group()
            rows.button("filters.delete", destructive: true) {
                YoruFilters.shared.remove(id: filter.id)
                saved()
                page.close()
            }
        }
    })
}

private func yoruShadowBanController(context: AccountContext) -> ViewController {
    var names: [Int64: String] = [:]
    return yoruPageController(context: context, title: { yoruText("filters.shadow", $0) }, setup: { page in
        var peerIds: [EnginePeer.Id] = []
        for dialogId in YoruFilters.shared.shadowBannedIds {
            let namespace = dialogId > 0 ? Namespaces.Peer.CloudUser : Namespaces.Peer.CloudChannel
            peerIds.append(EnginePeer.Id(namespace: namespace, id: EnginePeer.Id.Id._internalFromInt64Value(abs(dialogId))))
        }
        let _ = (context.engine.data.get(EngineDataMap(peerIds.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
        |> deliverOnMainQueue).start(next: { [weak page] peers in
            for (peerId, peer) in peers {
                if let peer {
                    names[yoruDialogId(peerId)] = peer.compactDisplayTitle
                }
            }
            page?.refresh()
        })
    }, rows: { rows in
        let page = rows.page
        rows.group()
        for dialogId in YoruFilters.shared.shadowBannedIds {
            rows.link(id: "\(dialogId)", title: names[dialogId] ?? "\(abs(dialogId))") {
                page.confirm(yoruText("filters.shadow.remove.text", page.lang), actionTitle: yoruText("filters.shadow.remove", page.lang)) {
                    YoruFilters.shared.setShadowBanned(false, dialogId)
                    page.refresh()
                }
            }
        }
        rows.notice("filters.shadow.note")
    })
}

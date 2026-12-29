import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import LegacyMediaPickerUI
import YoruSettings
import YoruPlugins

private let yoruExamplePlugin = """
// @id example.calc
// @name Calculator
// @version 1.0
// @author Yoru
// @description .calc 2+2*2 sends the result

yoru.settings([{ key: "full", type: "switch", title: "Show the expression", default: true }]);

yoru.command("calc", function (args) {
  if (!/^[0-9+*().,%/ -]+$/.test(args)) {
    yoru.toast("Only numbers and + - * / ( )");
    return null;
  }
  var result = Function("return (" + args.replace(/,/g, ".") + ")")();
  return yoru.get("full") ? args + " = " + result : String(result);
});
"""

private func yoruAuthorText(_ info: YoruPluginInfo, lang: String) -> String {
    if info.author.isEmpty {
        return ""
    }
    return yoruText("plugins.author", lang) + ": " + info.author
}

private func yoruPermissionsText(_ info: YoruPluginInfo, lang: String) -> String {
    let permissions = YoruPluginPermission.allCases.filter { info.permissions.contains($0) }
    let items = permissions.map { permission -> String in
        return "\u{2022} " + yoruText("plugins.permission." + permission.rawValue, lang)
    }
    return items.isEmpty ? yoruText("plugins.permission.none", lang) : items.joined(separator: "\n")
}

public func yoruInstallPlugin(context: AccountContext, source: String, present: @escaping (ViewController) -> Void, installed: @escaping () -> Void = {}) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let lang = presentationData.strings.baseLanguageCode
    guard let info = YoruPluginInfo(source: source) else {
        present(yoruAlert(context: context, title: nil, text: yoruText("plugins.invalid", lang), actionTitle: nil, action: {}))
        return
    }
    let paragraphs: [String] = [info.about, yoruAuthorText(info, lang: lang), yoruPermissionsText(info, lang: lang), yoruText("plugins.warning", lang)]
    let text = paragraphs.filter { !$0.isEmpty }.joined(separator: "\n\n")
    present(yoruAlert(context: context, title: "\(info.name) \(info.version)", text: text, actionTitle: yoruText("plugins.install", lang), action: {
        if YoruPluginManager.shared.install(source: source) != nil {
            installed()
        }
    }))
}

public func yoruPluginsController(context: AccountContext) -> ViewController {
    return yoruPageController(context: context, title: { yoruText("plugins", $0) }, observes: yoruPluginsDidChangeNotification, rows: { rows in
        let page = rows.page
        let install: (String) -> Void = { [weak page] source in
            yoruInstallPlugin(context: context, source: source, present: { controller in
                page?.viewController?.present(controller, in: .window(.root))
            }, installed: {
                page?.refresh()
            })
        }
        let plugins = YoruPluginManager.shared.list()
        if !plugins.isEmpty {
            rows.group("plugins.installed")
            for plugin in plugins {
                rows.link(id: plugin.info.id, title: plugin.info.name, label: plugin.hasFailed ? rows.text("plugins.failed") : (plugin.isEnabled ? plugin.info.version : rows.text("filters.off"))) {
                    page.push(yoruPluginController(context: context, id: plugin.info.id))
                }
            }
        }
        rows.group("plugins.add")
        rows.button("plugins.file") {
            page.viewController?.present(legacyICloudFilePicker(theme: page.presentationData.theme, completion: { urls in
                guard let url = urls.first else {
                    return
                }
                let isScoped = url.startAccessingSecurityScopedResource()
                let source = try? String(contentsOf: url, encoding: .utf8)
                if isScoped {
                    url.stopAccessingSecurityScopedResource()
                }
                install(source ?? "")
            }), in: .window(.root))
        }
        rows.button("plugins.clipboard") {
            install(UIPasteboard.general.string ?? "")
        }
        rows.button("plugins.example") {
            install(yoruExamplePlugin)
        }
        rows.notice("plugins.note")
    })
}

private func yoruPluginController(context: AccountContext, id: String) -> ViewController {
    let manager = YoruPluginManager.shared
    let name = manager.list().first(where: { $0.info.id == id })?.info.name ?? id
    return yoruPageController(context: context, title: { _ in name }, observes: yoruPluginsDidChangeNotification, rows: { rows in
        let page = rows.page
        guard let plugin = manager.list().first(where: { $0.info.id == id }) else {
            return
        }
        rows.group()
        rows.toggle("plugins.enabled", plugin.isEnabled) { manager.setEnabled($0, id: id) }
        let commands: [String] = plugin.commands.map { "." + $0 }
        let details: [String] = [plugin.info.about, yoruAuthorText(plugin.info, lang: rows.lang), commands.joined(separator: ", "), yoruPermissionsText(plugin.info, lang: rows.lang)]
        rows.note(details.filter { !$0.isEmpty }.joined(separator: "\n\n"))
        if !plugin.settings.isEmpty {
            rows.group("plugins.settings")
            for setting in plugin.settings {
                let value = manager.value(id: id, key: setting.key)
                switch setting.kind {
                case .toggle:
                    rows.toggle(id: setting.key, title: setting.title, value as? Bool ?? false) { manager.setValue($0, id: id, key: setting.key) }
                case .text:
                    rows.note(setting.title)
                    rows.field(value.flatMap { "\($0)" } ?? "", title: setting.title) { manager.setValue($0, id: id, key: setting.key) }
                case .choice:
                    let current = value.flatMap { "\($0)" } ?? ""
                    rows.choice(title: setting.title, titles: setting.options, selected: setting.options.firstIndex(of: current) ?? 0) { manager.setValue(setting.options[$0], id: id, key: setting.key) }
                case .button:
                    rows.button(id: setting.key, title: setting.title) { manager.press(id: id, key: setting.key) }
                case .note:
                    rows.note(setting.title)
                }
            }
        }
        let log = manager.log(id: id)
        if !log.isEmpty {
            rows.group("plugins.log")
            rows.note(log.suffix(30).joined(separator: "\n"))
            rows.button("plugins.log.copy") { UIPasteboard.general.string = log.joined(separator: "\n") }
        }
        rows.group()
        rows.button("plugins.delete", destructive: true) {
            page.confirm(yoruText("plugins.delete.text", page.lang), actionTitle: yoruText("plugins.delete", page.lang)) {
                manager.remove(id: id)
                page.close()
            }
        }
    })
}

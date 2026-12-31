import Foundation
import JavaScriptCore
import TelegramCore

private let yoruBootstrap = """
(function (host) {
  var hooks = { send: [], message: [], edited: [], deleted: [] };
  var commands = {};
  var menu = [];
  var settings = [];
  var values = JSON.parse(host.loadValues());
  var timers = {};
  var nextTimer = 1;
  function save() { host.saveValues(JSON.stringify(values)); }
  function text(value) { return typeof value === "string" ? value : (typeof value === "object" ? JSON.stringify(value) : String(value)); }
  var yoru = {
    version: host.version,
    language: host.language,
    on: function (name, handler) {
      if (!hooks[name]) { throw new Error("Unknown event: " + name); }
      if (name !== "send") { host.require("messages"); }
      hooks[name].push(handler);
    },
    command: function (name, handler) { commands[String(name).toLowerCase()] = handler; },
    menu: function (title, handler) { menu.push({ title: String(title), handler: handler }); },
    settings: function (items) {
      settings = items;
      items.forEach(function (item) {
        if (item.key && item.default !== undefined && values[item.key] === undefined) { values[item.key] = item.default; }
      });
    },
    get: function (key, fallback) { return values[key] === undefined ? fallback : values[key]; },
    set: function (key, value) { values[key] = value; save(); },
    send: function (chatId, value, options) { host.require("send"); host.send(String(chatId), text(value), Number(options && options.replyTo) || 0); },
    edit: function (chatId, id, value) { host.require("send"); host.edit(String(chatId), Number(id) || 0, text(value)); },
    history: function (chatId, limit) {
      host.require("messages");
      return new Promise(function (resolve) { host.history(String(chatId), Number(limit) || 50, function (json) { resolve(JSON.parse(json)); }); });
    },
    notify: function (title, value, delay) { host.notify(text(title), value === undefined ? "" : text(value), Number(delay) || 0); },
    toast: function (value) { host.toast(text(value)); },
    alert: function (title, value) { host.alert(text(title), value === undefined ? "" : text(value)); },
    copy: function (value) { host.copy(text(value)); },
    open: function (url) { host.open(String(url)); },
    log: function () { host.log(Array.prototype.map.call(arguments, text).join(" ")); }
  };
  globalThis.yoru = Object.freeze(yoru);
  globalThis.console = { log: yoru.log, warn: yoru.log, error: yoru.log, info: yoru.log };
  globalThis.setTimeout = function (handler, delay) {
    var id = nextTimer++;
    timers[id] = handler;
    host.timer(id, Number(delay) || 0);
    return id;
  };
  globalThis.clearTimeout = function (id) { delete timers[id]; };
  globalThis.setInterval = function (handler, delay) {
    var id = nextTimer++;
    var step = Math.max(Number(delay) || 0, 1000);
    function tick() { timers[id] = tick; host.timer(id, step); handler(); }
    timers[id] = tick;
    host.timer(id, step);
    return id;
  };
  globalThis.clearInterval = globalThis.clearTimeout;
  globalThis.fetch = function (url, options) {
    host.require("network");
    return new Promise(function (resolve, reject) {
      host.fetch(String(url), JSON.stringify(options || {}), function (status, body) {
        resolve({ status: status, ok: status >= 200 && status < 300, text: function () { return Promise.resolve(body); }, json: function () { return Promise.resolve(body).then(JSON.parse); } });
      }, function (error) { reject(new Error(error)); });
    });
  };
  return {
    timer: function (id) { var handler = timers[id]; delete timers[id]; if (handler) { handler(); } },
    send: function (chatId, value) {
      var match = /^[.]([^\\s]+)\\s*([\\s\\S]*)$/.exec(value);
      if (match && commands[match[1].toLowerCase()]) {
        var answer = commands[match[1].toLowerCase()](match[2], { chatId: chatId });
        if (answer && typeof answer.then === "function") {
          answer.then(function (late) { if (late !== undefined && late !== null && late !== false) { yoru.send(chatId, late); } }).catch(function (error) { yoru.toast(String(error)); });
          return null;
        }
        return answer === undefined || answer === null || answer === false ? null : text(answer);
      }
      for (var i = 0; i < hooks.send.length; i++) {
        var result = hooks.send[i]({ chatId: chatId, text: value });
        if (result === null || result === false) { return null; }
        if (typeof result === "string") { value = result; }
        else if (result && typeof result.text === "string") { value = result.text; }
      }
      return value;
    },
    event: function (name, json) { var message = JSON.parse(json); hooks[name].forEach(function (handler) { handler(message); }); },
    menu: function (index, json) { menu[index].handler(JSON.parse(json)); },
    change: function (key, json) {
      values[key] = JSON.parse(json).value;
      save();
      settings.forEach(function (item) { if (item.key === key && typeof item.onChange === "function") { item.onChange(values[key]); } });
    },
    press: function (key) { settings.forEach(function (item) { if (item.key === key && typeof item.onClick === "function") { item.onClick(); } }); },
    describe: function () {
      return JSON.stringify({
        hasSend: hooks.send.length > 0,
        events: ["message", "edited", "deleted"].filter(function (name) { return hooks[name].length > 0; }),
        commands: Object.keys(commands),
        menu: menu.map(function (item) { return item.title; }),
        settings: settings.map(function (item) { return { key: item.key || "", type: item.type || "note", title: item.title || "", options: item.options || [] }; }),
        defaults: JSON.stringify(settings.reduce(function (all, item) { if (item.key && item.default !== undefined) { all[item.key] = item.default; } return all; }, {}))
      });
    }
  };
})
"""

struct YoruPluginSurface: Equatable {
    var hasSend = false
    var events: Set<YoruMessageEvent> = []
    var commands: [String] = []
    var menu: [String] = []
    var settings: [YoruPluginSetting] = []
    var defaults = "{}"
}

struct YoruPluginEnvironment {
    let language: String
    let loadValues: () -> String
    let saveValues: (String) -> Void
    let send: (Int64, String, Int32?) -> Void
    let edit: (Int64, Int32, String) -> Void
    let history: (Int64, Int, @escaping ([YoruIncomingMessage]) -> Void) -> Void
    let notify: (String, String, Double) -> Void
    let toast: (String) -> Void
    let alert: (String, String) -> Void
    let copy: (String) -> Void
    let open: (String) -> Void
    let log: (String) -> Void
}

final class YoruPlugin {
    let info: YoruPluginInfo
    private let queue: DispatchQueue
    private let environment: YoruPluginEnvironment
    private var context: JSContext?
    private var bridge: JSValue?
    private var tasks: [URLSessionDataTask] = []
    private(set) var surface = YoruPluginSurface()

    init(info: YoruPluginInfo, queue: DispatchQueue, environment: YoruPluginEnvironment) {
        self.info = info
        self.queue = queue
        self.environment = environment
    }

    func load(source: String) -> Bool {
        guard let context = JSContext() else {
            return false
        }
        var failed = false
        let log = self.environment.log
        context.exceptionHandler = { _, exception in
            failed = true
            let line = exception?.objectForKeyedSubscript("line")?.toString() ?? "?"
            log("\(exception?.toString() ?? "error") (\(line))")
        }
        guard let host = JSValue(newObjectIn: context) else {
            return false
        }
        self.install(host: host, context: context)
        guard let bootstrap = context.evaluateScript(yoruBootstrap), let bridge = bootstrap.call(withArguments: [host]), !failed else {
            return false
        }
        self.context = context
        self.bridge = bridge
        context.evaluateScript(source, withSourceURL: URL(string: "\(self.info.id).js"))
        self.describe()
        return !failed
    }

    func unload() {
        for task in self.tasks {
            task.cancel()
        }
        self.tasks.removeAll()
        self.bridge = nil
        self.context = nil
    }

    private func install(host: JSValue, context: JSContext) {
        let environment = self.environment
        let permissions = self.info.permissions
        let set: (String, AnyObject) -> Void = { name, value in
            host.setObject(value, forKeyedSubscript: name as NSString)
        }
        set("version", "1" as NSString)
        set("language", environment.language as NSString)
        let loadValues: @convention(block) () -> String = { environment.loadValues() }
        set("loadValues", unsafeBitCast(loadValues, to: AnyObject.self))
        let saveValues: @convention(block) (String) -> Void = { environment.saveValues($0) }
        set("saveValues", unsafeBitCast(saveValues, to: AnyObject.self))
        let require: @convention(block) (String) -> Void = { name in
            guard let permission = YoruPluginPermission(rawValue: name), permissions.contains(permission) else {
                if let current = JSContext.current() {
                    current.exception = JSValue(newErrorFromMessage: "Add \"\(name)\" to @permissions", in: current)
                }
                return
            }
        }
        set("require", unsafeBitCast(require, to: AnyObject.self))
        let send: @convention(block) (String, String, Double) -> Void = { chatId, text, replyTo in
            if permissions.contains(.send), let chatId = Int64(chatId), !text.isEmpty {
                let replyToId = Int32(exactly: replyTo) ?? 0
                environment.send(chatId, text, replyToId > 0 ? replyToId : nil)
            }
        }
        set("send", unsafeBitCast(send, to: AnyObject.self))
        let edit: @convention(block) (String, Double, String) -> Void = { chatId, id, text in
            if permissions.contains(.send), let chatId = Int64(chatId), let id = Int32(exactly: id), id > 0, !text.isEmpty {
                environment.edit(chatId, id, text)
            }
        }
        set("edit", unsafeBitCast(edit, to: AnyObject.self))
        let history: @convention(block) (String, Double, JSValue) -> Void = { [weak self] chatId, limit, resolve in
            guard permissions.contains(.messages), let chatId = Int64(chatId) else {
                resolve.call(withArguments: ["[]"])
                return
            }
            environment.history(chatId, Int(max(1.0, min(limit, 500.0))), { [weak self] messages in
                self?.queue.async {
                    guard let self, self.context != nil else {
                        return
                    }
                    resolve.call(withArguments: [self.json(messages.map(self.values))])
                }
            })
        }
        set("history", unsafeBitCast(history, to: AnyObject.self))
        let notify: @convention(block) (String, String, Double) -> Void = { environment.notify($0, $1, $2) }
        set("notify", unsafeBitCast(notify, to: AnyObject.self))
        let toast: @convention(block) (String) -> Void = { environment.toast($0) }
        set("toast", unsafeBitCast(toast, to: AnyObject.self))
        let alert: @convention(block) (String, String) -> Void = { environment.alert($0, $1) }
        set("alert", unsafeBitCast(alert, to: AnyObject.self))
        let copy: @convention(block) (String) -> Void = { environment.copy($0) }
        set("copy", unsafeBitCast(copy, to: AnyObject.self))
        let open: @convention(block) (String) -> Void = { environment.open($0) }
        set("open", unsafeBitCast(open, to: AnyObject.self))
        let log: @convention(block) (String) -> Void = { environment.log($0) }
        set("log", unsafeBitCast(log, to: AnyObject.self))
        let timer: @convention(block) (Int, Double) -> Void = { [weak self] id, delay in
            guard let self else {
                return
            }
            self.queue.asyncAfter(deadline: .now() + max(0.0, min(delay, 24.0 * 60.0 * 60.0 * 1000.0)) / 1000.0, execute: { [weak self] in
                let _ = self?.bridge?.invokeMethod("timer", withArguments: [id])
            })
        }
        set("timer", unsafeBitCast(timer, to: AnyObject.self))
        let fetch: @convention(block) (String, String, JSValue, JSValue) -> Void = { [weak self] url, options, resolve, reject in
            self?.fetch(url: url, options: options, resolve: resolve, reject: reject)
        }
        set("fetch", unsafeBitCast(fetch, to: AnyObject.self))
    }

    private func fetch(url: String, options: String, resolve: JSValue, reject: JSValue) {
        guard self.info.permissions.contains(.network), let url = URL(string: url), url.scheme == "https" || url.scheme == "http" else {
            reject.call(withArguments: ["Invalid address"])
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 30.0)
        if let data = options.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let method = values["method"] as? String {
                request.httpMethod = method.uppercased()
            }
            for (name, value) in values["headers"] as? [String: Any] ?? [:] {
                request.setValue("\(value)", forHTTPHeaderField: name)
            }
            if let body = values["body"] as? String {
                request.httpBody = body.data(using: .utf8)
            }
        }
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self else {
                return
            }
            self.queue.async {
                guard self.context != nil else {
                    return
                }
                if let response = response as? HTTPURLResponse {
                    let body = String(data: (data ?? Data()).prefix(8 * 1024 * 1024), encoding: .utf8) ?? ""
                    resolve.call(withArguments: [response.statusCode, body])
                } else {
                    reject.call(withArguments: [error?.localizedDescription ?? "Network error"])
                }
            }
        }
        self.tasks.removeAll(where: { $0.state == .completed })
        self.tasks.append(task)
        task.resume()
    }

    func describe() {
        guard let text = self.bridge?.invokeMethod("describe", withArguments: [])?.toString(), let data = text.data(using: .utf8), let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        var surface = YoruPluginSurface()
        surface.hasSend = value["hasSend"] as? Bool ?? false
        surface.events = Set((value["events"] as? [String] ?? []).compactMap(YoruMessageEvent.init(rawValue:)))
        surface.commands = value["commands"] as? [String] ?? []
        surface.menu = value["menu"] as? [String] ?? []
        surface.settings = (value["settings"] as? [[String: Any]] ?? []).compactMap { item in
            guard let kind = YoruPluginSetting.Kind(rawValue: item["type"] as? String ?? "") else {
                return nil
            }
            return YoruPluginSetting(key: item["key"] as? String ?? "", kind: kind, title: item["title"] as? String ?? "", options: (item["options"] as? [Any] ?? []).map { "\($0)" })
        }
        surface.defaults = value["defaults"] as? String ?? "{}"
        self.surface = surface
    }

    func processOutgoing(dialogId: Int64, text: String) -> String? {
        guard let bridge = self.bridge, let result = bridge.invokeMethod("send", withArguments: [NSNumber(value: dialogId), text]) else {
            return text
        }
        if result.isNull {
            return nil
        }
        return result.isString ? result.toString() : text
    }

    private func json(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value) else {
            return "{}"
        }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    private func values(_ message: YoruIncomingMessage) -> [String: Any] {
        var values: [String: Any] = [
            "id": message.id,
            "chatId": NSNumber(value: message.dialogId),
            "chatTitle": message.chatTitle,
            "authorId": NSNumber(value: message.authorId),
            "authorName": message.authorName,
            "text": message.text,
            "isOutgoing": message.isOutgoing,
            "date": message.timestamp,
        ]
        if let replyToId = message.replyToId {
            values["replyTo"] = replyToId
        }
        return values
    }

    func received(_ event: YoruMessageEvent, _ message: YoruIncomingMessage) {
        let _ = self.bridge?.invokeMethod("event", withArguments: [event.rawValue, self.json(self.values(message))])
    }

    func pressMenu(index: Int, message: YoruIncomingMessage) {
        let _ = self.bridge?.invokeMethod("menu", withArguments: [index, self.json(self.values(message))])
    }

    func change(key: String, value: Any) {
        let _ = self.bridge?.invokeMethod("change", withArguments: [key, self.json(["value": value])])
    }

    func press(key: String) {
        let _ = self.bridge?.invokeMethod("press", withArguments: [key])
    }
}

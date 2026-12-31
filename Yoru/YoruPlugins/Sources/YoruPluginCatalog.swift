import Foundation

public func yoruPluginCatalog(_ lang: String) -> [String] {
    return lang.hasPrefix("ru") ? yoruRussianPlugins : yoruEnglishPlugins
}

private let yoruRussianPlugins: [String] = [
#"""
// @id yoru.reminders
// @name Напоминания
// @version 1.0
// @author Yoru
// @description .напомни 10м выключить чайник пришлёт уведомление, даже если Yoru закрыт. Время: с, м, ч, д.

var units = { "с": 1, "м": 60, "ч": 3600, "д": 86400, "s": 1, "m": 60, "h": 3600, "d": 86400 };

function remind(args) {
  var match = /^(\d+)\s*([а-яa-z])[а-яa-z]*\s+([\s\S]+)$/i.exec(args);
  var unit = match && units[match[2].toLowerCase()];
  if (!unit) {
    yoru.toast("Пример: .напомни 10м выключить чайник");
    return null;
  }
  yoru.notify("Напоминание", match[3], Number(match[1]) * unit);
  yoru.toast("Напомню через " + match[1] + " " + match[2]);
  return null;
}

yoru.command("напомни", remind);
yoru.command("remind", remind);
"""#,
#"""
// @id yoru.templates
// @name Шаблоны
// @version 1.0
// @author Yoru
// @description .ш имя отправляет сохранённый текст, .ш+ имя текст сохраняет, .ш- имя удаляет, .ш показывает список

function find(name) { return yoru.get("items", {})[name.toLowerCase()]; }

yoru.command("ш+", function (args) {
  var match = /^(\S+)\s+([\s\S]+)$/.exec(args);
  if (!match) {
    yoru.toast("Пример: .ш+ адрес Москва, Тверская 1");
    return null;
  }
  var items = yoru.get("items", {});
  items[match[1].toLowerCase()] = match[2];
  yoru.set("items", items);
  yoru.toast("Сохранено: " + match[1]);
  return null;
});

yoru.command("ш-", function (args) {
  var items = yoru.get("items", {});
  delete items[args.trim().toLowerCase()];
  yoru.set("items", items);
  yoru.toast("Удалено: " + args.trim());
  return null;
});

yoru.command("ш", function (args) {
  var name = args.trim();
  if (!name) {
    var names = Object.keys(yoru.get("items", {}));
    yoru.alert("Шаблоны", names.length ? names.join("\n") : "Пока пусто");
    return null;
  }
  if (find(name) === undefined) {
    yoru.toast("Нет шаблона " + name);
    return null;
  }
  return find(name);
});
"""#,
#"""
// @id yoru.deleted
// @name Кто удалил
// @version 1.0
// @author Yoru
// @description Сообщает, когда собеседник удаляет сообщение
// @permissions messages

yoru.settings([
  { key: "private", type: "switch", title: "Только личные чаты", default: true }
]);

var waiting = {};

yoru.on("deleted", function (message) {
  if (message.isOutgoing || (yoru.get("private") && message.chatId < 0)) {
    return;
  }
  var list = waiting[message.chatId];
  if (list) {
    list.push(message);
    return;
  }
  list = waiting[message.chatId] = [message];
  setTimeout(function () {
    delete waiting[message.chatId];
    var texts = list.slice(0, 3).map(function (item) { return item.text || "Без текста"; });
    yoru.notify(message.chatTitle + ": удалено сообщений " + list.length, texts.join("\n"));
  }, 2000);
});
"""#,
#"""
// @id example.autoreply
// @name Автоответ
// @version 1.1
// @author Yoru
// @description Отвечает на первое личное сообщение, пока включён
// @permissions messages, send

yoru.settings([
  { key: "text", type: "text", title: "Текст ответа", default: "Сейчас занят, отвечу позже" }
]);

var answered = {};

yoru.on("message", function (message) {
  var isPrivate = message.chatId > 0 && message.authorId === message.chatId;
  if (message.isOutgoing || !isPrivate || answered[message.chatId]) {
    return;
  }
  answered[message.chatId] = true;
  yoru.send(message.chatId, yoru.get("text"), { replyTo: message.id });
});
"""#,
#"""
// @id example.replace
// @name Автозамена
// @version 1.0
// @author Yoru
// @description Заменяет -> на стрелку и -- на тире при отправке

yoru.on("send", function (message) {
  return message.text.replace(/->/g, "\u2192").replace(/--/g, "\u2014");
});
"""#,
#"""
// @id example.calc
// @name Калькулятор
// @version 1.0
// @author Yoru
// @description .calc 2+2*2 отправляет ответ

yoru.settings([{ key: "full", type: "switch", title: "Показывать пример", default: true }]);

yoru.command("calc", function (args) {
  if (!/^[0-9+*().,%/ -]+$/.test(args)) {
    yoru.toast("Только числа и + - * / ( )");
    return null;
  }
  var result = Function("return (" + args.replace(/,/g, ".") + ")")();
  return yoru.get("full") ? args + " = " + result : String(result);
});
"""#,
#"""
// @id example.weather
// @name Погода
// @version 1.0
// @author Yoru
// @description .погода Москва отправляет погоду в чат
// @permissions network, send

yoru.command("погода", async function (city) {
  var response = await fetch("https://wttr.in/" + encodeURIComponent(city || "Moscow") + "?format=3&lang=ru");
  if (!response.ok) {
    yoru.toast("Погода недоступна");
    return null;
  }
  return (await response.text()).trim();
});
"""#,
#"""
// @id example.words
// @name Счётчик слов
// @version 1.0
// @author Yoru
// @description Пункт меню сообщения: сколько в нём слов и символов

yoru.menu("Посчитать слова", function (message) {
  var words = message.text.trim().split(/\s+/).filter(Boolean).length;
  yoru.toast(words + " слов, " + message.text.length + " символов");
});
"""#,
]

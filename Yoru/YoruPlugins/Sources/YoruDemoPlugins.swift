#if targetEnvironment(simulator)
import Foundation

public func yoruDemoPlugins(_ lang: String) -> [String] {
    return lang.hasPrefix("ru") ? yoruRussianDemoPlugins : yoruEnglishDemoPlugins
}

private let yoruRussianDemoPlugins: [String] = [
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

private let yoruEnglishDemoPlugins: [String] = [
#"""
// @id example.calc
// @name Calculator
// @version 1.0
// @author Yoru
// @description .calc 2+2*2 sends the answer

yoru.settings([{ key: "full", type: "switch", title: "Show the Expression", default: true }]);

yoru.command("calc", function (args) {
  if (!/^[0-9+*().,%/ -]+$/.test(args)) {
    yoru.toast("Only numbers and + - * / ( )");
    return null;
  }
  var result = Function("return (" + args.replace(/,/g, ".") + ")")();
  return yoru.get("full") ? args + " = " + result : String(result);
});
"""#,
#"""
// @id example.words
// @name Word Counter
// @version 1.0
// @author Yoru
// @description A message menu item that counts words and characters

yoru.menu("Count Words", function (message) {
  var words = message.text.trim().split(/\s+/).filter(Boolean).length;
  yoru.toast(words + " words, " + message.text.length + " characters");
});
"""#,
]
#endif

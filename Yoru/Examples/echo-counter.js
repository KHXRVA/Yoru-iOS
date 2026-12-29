// @id example.words
// @name Счётчик слов
// @version 1.0
// @author Yoru
// @description Пункт меню сообщения: сколько в нём слов и символов

yoru.menu("Посчитать слова", function (message) {
  var words = message.text.trim().split(/\s+/).filter(Boolean).length;
  yoru.toast(words + " слов, " + message.text.length + " символов");
});

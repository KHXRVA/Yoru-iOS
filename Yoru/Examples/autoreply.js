// @id example.autoreply
// @name Автоответ
// @version 1.0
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
  yoru.send(message.chatId, yoru.get("text"));
});

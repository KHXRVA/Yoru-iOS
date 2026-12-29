// @id example.replace
// @name Автозамена
// @version 1.0
// @author Yoru
// @description Заменяет -> на стрелку и -- на тире при отправке

yoru.on("send", function (message) {
  return message.text.replace(/->/g, "\u2192").replace(/--/g, "\u2014");
});

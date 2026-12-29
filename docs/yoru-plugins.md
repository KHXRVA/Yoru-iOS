# Плагины Yoru

Плагин это один файл `.js`. Пришлите его в любой чат и выберите «Yoru → Установить плагин» в меню сообщения или откройте его в Настройки → Yoru → Плагины. Готовые примеры лежат в [Yoru/Examples](../Yoru/Examples).

## Начало файла

```js
// @id my.plugin
// @name Мой плагин
// @version 1.0
// @author Имя
// @description Что он делает
// @permissions messages, send, network
```

`@id` и `@name` обязательны. В `@id` можно использовать латинские буквы, цифры, точку, дефис и подчёркивание. Просите только те разрешения, которые нужны:

| Разрешение | Что даёт |
|---|---|
| `messages` | читать новые сообщения: `yoru.on("message")` |
| `send` | отправлять сообщения: `yoru.send` |
| `network` | выходить в интернет: `fetch` |

## Что умеет плагин

```js
yoru.on("send", function (message) { return message.text + "!"; });
yoru.on("message", function (message) { yoru.log(message.authorName, message.text); });
yoru.command("ping", function (args, chat) { return "pong " + args; });
yoru.menu("Мой пункт", function (message) { yoru.toast(message.text); });
```

- `on("send")` получает `{ chatId, text }`. Верните строку, чтобы изменить сообщение, `null`, чтобы не отправлять его, или ничего, чтобы оставить как есть.
- `on("message")` и `menu` получают `{ id, chatId, authorId, authorName, text, isOutgoing }`. `chatId` личного чата положительный, группы и канала отрицательный.
- `command("ping")` срабатывает, когда вы отправляете `.ping`. Верните текст, который уйдёт вместо команды, или `null`. Команда может быть `async`, тогда ответ отправится, когда будет готов, и нужно разрешение `send`.

Обработчик отправки должен уложиться в 1,5 секунды, иначе сообщение уйдёт без изменений.

## Функции

`yoru.send(chatId, text)`, `yoru.toast(text)`, `yoru.alert(title, text)`, `yoru.copy(text)`, `yoru.open(url)`, `yoru.log(...)`, `yoru.get(key, запасное)`, `yoru.set(key, value)`, `yoru.language`, а также `fetch`, `setTimeout`, `clearTimeout` и `console.log`.

## Настройки

```js
yoru.settings([
  { key: "on", type: "switch", title: "Включить", default: true },
  { key: "name", type: "text", title: "Имя", default: "" },
  { key: "mode", type: "choice", title: "Режим", options: ["a", "b"], default: "a" },
  { key: "reset", type: "button", title: "Сбросить", onClick: function () { yoru.set("name", ""); } },
  { type: "note", title: "Пояснение" }
]);
```

Значение читается через `yoru.get("on")`. Ошибки и `yoru.log` видны на странице плагина в журнале.

Плагин не видит файлы, контакты и данные аккаунта. Плагины exteraGram для Android здесь не работают.

# Плагины Yoru

Плагин это один файл `.js`. Пришлите его в любой чат и выберите «Yoru → Установить плагин» в меню сообщения или откройте его в Настройки → Yoru → Плагины. Там же есть готовые плагины, их код лежит в [YoruPluginCatalog.swift](../Yoru/YoruPlugins/Sources/YoruPluginCatalog.swift), а версии для английского интерфейса в [YoruPluginCatalogEnglish.swift](../Yoru/YoruPlugins/Sources/YoruPluginCatalogEnglish.swift).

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
| `messages` | читать сообщения: `yoru.on("message")`, `"edited"`, `"deleted"` и `yoru.history` |
| `send` | отправлять и править сообщения: `yoru.send`, `yoru.edit` |
| `network` | выходить в интернет: `fetch` |

## Проверка плагинов

Yoru показывает, проверен ли файл:

- **Проверено Yoru:** одобрен именно этот файл. После любого изменения, даже одного пробела, это уже другой файл, и отметку нужно получать заново.
- **Не проверено Yoru:** плагин можно поставить, но имя автора указал он сам.
- **Заблокирован Yoru:** плагин нельзя поставить или включить, а уже установленный выключится. Рядом написана причина.

Имя Yoru в `@name` и `@author` могут использовать только одобренные плагины, остальные с ним не установятся. Это касается слов Yoru и Йору, названий вроде YoruGram, YoruHelp, Yoru Team и похожих написаний, например Y0ru. Имена, где Yoru только часть другого слова, как Yoruichi, подходят.

Чтобы плагин проверили, пришлите файл в [@YoruHelp_bot](https://t.me/YoruHelp_bot).

## Что умеет плагин

```js
yoru.on("send", function (message) { return message.text + "!"; });
yoru.on("message", function (message) { yoru.log(message.authorName, message.text); });
yoru.command("ping", function (args, chat) { return "pong " + args; });
yoru.menu("Мой пункт", function (message) { yoru.toast(message.text); });
```

- `on("send")` получает `{ chatId, text }`. Верните строку, чтобы изменить сообщение, `null`, чтобы не отправлять его, или ничего, чтобы оставить как есть.
- `on("message")`, `on("edited")`, `on("deleted")` и `menu` получают `{ id, chatId, chatTitle, authorId, authorName, text, isOutgoing, date, replyTo }`. Событие `deleted` приходит, если для чата включено сохранение удалённых. `chatId` личного чата положительный, группы и канала отрицательный.
- `command("ping")` срабатывает, когда вы отправляете `.ping`. Верните текст, который уйдёт вместо команды, или `null`. Команда может быть `async`, тогда ответ отправится, когда будет готов, и нужно разрешение `send`.

Обработчик отправки должен уложиться в 1,5 секунды, иначе сообщение уйдёт без изменений.

## Функции

`yoru.send(chatId, text, { replyTo: id })`, `yoru.edit(chatId, id, text)`, `yoru.history(chatId, сколько)` (возвращает Promise со списком сообщений, сохранённых на телефоне, до 500), `yoru.notify(title, text, секунд)` (уведомление сразу или через указанное время, приходит и при закрытом приложении), `yoru.toast(text)`, `yoru.alert(title, text)`, `yoru.copy(text)`, `yoru.open(url)`, `yoru.log(...)`, `yoru.get(key, запасное)`, `yoru.set(key, value)`, `yoru.language`, а также `fetch`, `setTimeout`, `setInterval`, `clearTimeout`, `clearInterval` и `console.log`. Таймеры идут, только пока приложение работает.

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

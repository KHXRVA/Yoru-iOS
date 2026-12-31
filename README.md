<p align="center"><img src=".github/Yoru.svg" width="560" alt="Yoru"></p>

<p align="center"><b>Ночной клиент Telegram для iPhone</b><br>В разработке · <a href="https://t.me/YoruGram">Канал</a> · <a href="https://github.com/KHXRVA/Yoru">Windows и Linux</a> · <a href="https://github.com/KHXRVA/Yoru-Android">Android</a> · <a href="#english">English</a></p>

Yoru («ёру», по-японски «ночь») это неофициальный клиент Telegram с режимом призрака, сохранением удалённых сообщений, историей правок, фильтрами и плагинами. На базе [Swiftgram](https://github.com/Swiftgram/Telegram-iOS) и [Telegram для iOS](https://github.com/TelegramMessenger/Telegram-iOS).

> В разработке: готовой сборки для всех пока нет, функции ещё проверяются на айфоне.

## Yoru на всех платформах

| Платформа | Где найти |
|---|---|
| Windows и Linux | [KHXRVA/Yoru](https://github.com/KHXRVA/Yoru) |
| Android | [KHXRVA/Yoru-Android](https://github.com/KHXRVA/Yoru-Android), в разработке |
| iPhone | этот репозиторий, в разработке |

## Возможности

- **Призрак:** скрывает прочтение, «в сети», набор текста и просмотр историй. Исключения для каждого чата, включение вместе с режимом «Фокусирование» айфона.
- **Удалённые и правки:** сообщения остаются в чате вместе с фото, видео, голосовыми и файлами. Лимит и срок хранения, история правок, дата удаления и прочтения.
- **Фильтры:** слова и регулярные выражения, общие и для отдельного чата, теневой бан. Формат тот же, что в Yoru для ПК.
- **Чаты:** скриншоты сообщений, подробности, пересылка из защищённых чатов, закреплённые реакции, качество голосовых, режим стримера.
- **Плагины:** на JavaScript, см. [описание](docs/yoru-plugins.md).

Настройки: Настройки → Yoru.

## Сборка

Приложение собирается в GitHub Actions на `xcode-27`, файл `.github/workflows/yoru.yml`.

1. Сделайте форк и включите Actions.
2. Добавьте секреты `TELEGRAM_API_ID` и `TELEGRAM_API_HASH` со своими значениями с [my.telegram.org](https://my.telegram.org).
3. Отправьте коммит в ветку `yoru` и скачайте `Yoru.ipa` со страницы запуска.
4. Подпишите файл своим сертификатом и установите.

## English

Work in progress: there is no tested build yet.

Yoru is an unofficial Telegram client for iPhone with ghost mode, saved deleted messages, edit history, filters and JavaScript plugins. It is built on Swiftgram and Telegram for iOS. To build it, fork the repository, add the two secrets above and push to the `yoru` branch.

Yoru is also available for [Windows and Linux](https://github.com/KHXRVA/Yoru) and is being made for [Android](https://github.com/KHXRVA/Yoru-Android).

## Благодарности и лицензия

[Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS), [Swiftgram](https://github.com/Swiftgram/Telegram-iOS), [AyuGram](https://github.com/AyuGram). Код распространяется по лицензии GPL, как и исходный Telegram для iOS. Yoru не связан с Telegram.

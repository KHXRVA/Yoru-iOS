<p align="center"><img src=".github/Yoru.svg" width="560" alt="Yoru"></p>

<p align="center"><b>A night Telegram client for iPhone</b><br><a href="https://t.me/YoruGram">Channel</a> · <a href="https://github.com/KHXRVA/Yoru">Windows and Linux</a> · <a href="https://github.com/KHXRVA/Yoru-Android">Android</a> · <a href="README-RU.md">Русский</a></p>

Yoru ("night" in Japanese) is an unofficial Telegram client based on [Swiftgram](https://github.com/Swiftgram/Telegram-iOS) and [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS).

> In development: there is no public build yet, the features are still being tested on an iPhone.

## Yoru on every platform

| Platform | Where |
|---|---|
| Windows and Linux | [KHXRVA/Yoru](https://github.com/KHXRVA/Yoru) |
| Android | [KHXRVA/Yoru-Android](https://github.com/KHXRVA/Yoru-Android), in development |
| iPhone | this repository, in development |

## Features

- **Ghost mode:** hides read marks, online status, typing and story views. Per-chat exceptions, can turn on together with an iPhone Focus.
- **Deleted and edited messages:** stay in the chat with photos, videos, voice messages and files. Size limit and storage period, edit history, deletion and read dates.
- **Filters:** words and regular expressions, for all chats or a single one, shadow ban. Same format as in Yoru for the desktop.
- **Chats:** message screenshots, details, forwarding from protected chats, pinned reactions, voice quality, streamer mode.
- **Plugins:** in JavaScript, approved ones are marked "Verified by Yoru", see the [description](docs/yoru-plugins.md) (in Russian).
- **Badges and announcements:** once an hour, while the app is open, Yoru asks [@YoruHelp_bot](https://t.me/YoruHelp_bot) for supporter badges, news, and the lists of verified plugins and temporarily disabled features. The answer is signed. Like any inline bot, it can see which account asks. It saves the ID only when a badge given out by username is waiting for that account.

Settings: Settings → Yoru.

## Building

The app is built by GitHub Actions, see `.github/workflows/yoru.yml`.

1. Fork the repository and enable Actions.
2. Add the secrets `TELEGRAM_API_ID` and `TELEGRAM_API_HASH` with your own values from [my.telegram.org](https://my.telegram.org).
3. Push a commit to the `yoru` branch and download `Yoru-<version>-<build>.ipa` from the run page.
4. Sign the file with your certificate and install it.

## Credits and license

[Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS), [Swiftgram](https://github.com/Swiftgram/Telegram-iOS), [AyuGram](https://github.com/AyuGram). The code is distributed under the GPL, like the original Telegram for iOS. Yoru is not affiliated with Telegram.

# PanderFlix iOS (v2.5.0)

Нативный клиент PanderFlix для iPhone и iPad на **SwiftUI + AVFoundation + Metal** с дизайном **Apple Liquid Glass**, режимом **Ambient Light**, глубокими ссылками (`panderflix://` и `https://kino.gamepander.ru/watch/...`), торрент-стримингом (`/pf-cinema/api/stream/start`), AniLiberty, PanderVision 4K, офлайн-загрузками (включая «Умный офлайн»), ASS/SSA и WebVTT субтитрами, PiP, AirPlay, Watch Party и TV Handoff.

## Как собрать `.ipa` через GitHub Actions

Поскольку сборка iOS-приложений требует macOS и Xcode, в репозитории настроен workflow [build-ipa.yml](.github/workflows/build-ipa.yml).

1. Создайте новый (приватный или публичный) репозиторий на GitHub (например, `panderflix-ios`).
2. Отправьте содержимое папки `PanderFlixIOS` в ветку `main`:
   ```bash
   cd E:\jellyfin\PanderFlixIOS
   git remote add origin https://github.com/<ВАШ_НИК>/panderflix-ios.git
   git push -u origin main
   ```
3. Откройте вкладку **Actions** в репозитории GitHub — запустится workflow **Build Unsigned iOS IPA**.
   (Также его можно запустить вручную кнопкой **Run workflow**.)
4. После завершения (~3–5 минут) скачайте артефакт **`PanderFlix-iOS-IPA`** — внутри находится файл **`PanderFlix.ipa`**.

## Установка на iPhone / iPad

Полученный `PanderFlix.ipa` собран без Apple Developer подписи (`CODE_SIGNING_ALLOWED=NO`). Его можно установить любым привычным способом:
- **AltStore / SideStore** (подпись бесплатным Apple ID раз в 7 дней)
- **Sideloadly** (с ПК/Mac по кабелю или Wi-Fi)
- **TrollStore** (постоянная установка без переподписи на поддерживаемых версиях iOS)
- **ESign / Scarlet / Feather** (если есть корпоративный или личный `.p12` сертификат)

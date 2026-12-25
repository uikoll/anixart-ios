# AnixArt iOS — бэклог паритета и протокол проверки

Документ для того, кто продолжает порт после первой итерации (27 Swift-файлов, ~11.7k строк, сборка `721fb93` зелёная).
Спецификации, снятые с Android-APK, лежат в `docs/specs/`:

- `ui_inventory.md` — полная инвентаризация экранов, тем, цветов, иконок, строк (118 KB)
- `auth_profile.md` — авторизация, профиль, списки, настройки, коды ошибок
- `discovery.md` — Главная, Обзор, поиск, расписание, лента, уведомления
- `release_player.md` — релиз, эпизоды, плееры, парсеры, комментарии, коллекции, статьи
- `api_endpoints.txt` — все Retrofit-интерфейсы с путями и параметрами

---

## 0. Среда и правила работы

- **Репозиторий:** `https://github.com/uikoll/anixart-ios` (публичный), ветка `main`.
- **Локальная папка:** `C:\Users\user\Desktop\портировать на айфон\AnixArt-iOS` (Windows).
- **Сборка IPA только на macOS/Xcode.** На Windows собрать нельзя. Рабочий цикл без Mac:
  1. `git push origin main`;
  2. GitHub Actions (`macos-15`) собирает проект XcodeGen → xcodebuild → IPA → релиз `build`;
  3. лог: `https://github.com/uikoll/anixart-ios/releases/download/build/build.log`
     (`curl -L -o build.log <url>`, искать `error:`), IPA: `.../AnixArt-11.2-unsigned.ipa`.
  4. Запуск вручную: `gh workflow run build.yml` или `POST /repos/uikoll/anixart-ios/actions/workflows/<id>/dispatches`.
- **Правка `.github/workflows/*.yml`:** токену нужен scope `workflow` (у локального git-креденшела он есть, у GitHub-MCP — нет). Если workflow трогать не нужно — не трогать.
- **Локально на Mac:**
  ```bash
  brew install xcodegen
  xcodegen generate
  xcodebuild -project AnixArt.xcodeproj -scheme AnixArt -configuration Release -sdk iphoneos \
    -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
  ```
  Симулятор: `xcodebuild -project AnixArt.xcodeproj -scheme AnixArt -destination 'platform=iOS Simulator,name=iPhone 16' build`.
- **project.yml — источник правды** для Info.plist, bundle id (`com.swiftsoft.anixart`), иконок, ассетов. Бинарные ассеты в git кладутся в `assets_b64/` (workflow декодирует `AppIcon-1024.png.b64.1..3`). Для новых бинарников добавляй шаг декодирования в workflow или храни как текст/base64.
- **Стиль кода:** Swift 5.9, SwiftUI, iOS 16+, без сторонних SPM-зависимостей без необходимости. Переиспользовать: `Palette`/`Theme.swift`, `RemoteImage`, `PagedFeed`, `ReleaseGrid`, `PagedReleasesView` и т.д., маршруты — `Route` + `RouteView` (`App/Navigation.swift`), API — `APIClient`/`AnixartAPI.swift`. Никаких заглушек и TODO в UI: либо работает, либо кнопка скрыта.
- **Правила API (критично, проверено на живом сервере):**
  - Все ответы HTTP 200 с полем `code` (0 успех, 1 ошибка, 401 токен, 402/403 бан). `token` — всегда query-параметр, даже в POST.
  - Пагинация **0-based**, страница 25; `total_page_count` у `filter` врёт (0) → листать до короткой/пустой страницы (`PagedFeed` уже так умеет).
  - `search/releases/{page}` — заголовок `API-Version: v2`, ответ `{code, related, releases}`, тело `{query, searchBy}`.
  - `search/channels`, `search/articles` — snake_case поля тела (`is_blog`, `is_subscribed`, `permission`, `channel_id`).
  - `favorite/all`, `profile/list/all` — `sort` 1..8 обязателен, `filter_announce` 0/1/2.
  - Комментарии: `vote` 1 = лайк, 2 = дизлайк; повторный тот же — снять. Ответы: `POST {prefix}/replies/{commentId}/0?sort={page}`.
  - `auth/*` — form-urlencoded, `X-Long-Code: 1` на signUp/resend/restore. Коды ошибок: signIn 2 логин / 3 пароль; verify 7..11; restore verify 4..6.
  - `episode/{r}` → `episode/{r}/{type}` → `episode/{r}/{type}/{source}?sort=1|2`; `episode/target/{r}/{source}/{pos}` — свежая ссылка; `episode/watch`, `history/add` — только с токеном.
  - `related/{id}/{page}` — `API-Version: v2`.
  - Парсеры/плеер: см. `docs/specs/release_player.md` §4.
  - Полный разбор — в `docs/specs/*.md`; при расхождении кода и спеки — перепроверять живым запросом и фиксировать в `docs/QA_REPORT.md`.

---

## 1. QA существующего порта (P0 — сделать первым)

Цель: найти и исправить реальные баги до добавления фич.

1. **Сборка:** зелёная, `0 error`. Просмотреть `build.log` на новые warning'ы.
2. **Контракт API против живого сервера** (`https://api-s.anixsekai.com/`, UA `AnixartApp/11.2-26122510 (Android 16; SDK 36; arm64-v8a; sms SM-S918B; ru)`):
   - `GET config/urls?version_code=26122510&is_beta=false&token=` → `api_urls[]`
   - `POST filter/0` и `POST filter/1` с `{"sort":0}` → разные страницы, по 25; `extended_mode=true`
   - `POST search/releases/0` + `API-Version: v2` + `{"query":"Наруто","searchBy":0}` → `releases[]`
   - `POST search/collections/0`, `search/profiles/0`, `search/channels/0` → `content[]`
   - `GET episode/21054` → types; `GET episode/21054/{type}` → sources; `GET episode/21054/{type}/{src}?sort=1` → episodes; `GET episode/target/21054/{src}/1`
   - `GET release/random?extended_mode=true`, `GET release/20512?extended_mode=true`
   - `GET release/comment/all/20512/0?sort=1` → 25 шт., `total_page_count`=8; `POST release/comment/replies/{id}/0?sort=0`
   - `GET schedule`, `GET collection/367285`, `GET collection/367285/releases/0`, `GET collection/hub`, `GET discover/hub?recommendations_previous_page=-1&collections_previous_page=-1`
   - `POST channel/all/0` с `{"sort":1}`; `GET channel/1`
   - Сверить ключи JSON с тем, что читают `Models.swift`/экраны (особенно: `Release.image/poster`, `status`, `profile_list_status`, `Episode.iframe/url`, `Comment.vote`, `Collection.creator/releases_preview/release_count`, `Channel.cover/avatar`, `Article.payload.blocks[].type/data`).
   - Проверить, что везде, где нужен токен, при `401` показывается `NeedAuthPane` или открывается `AuthView`, а не «Ошибка сервера».
3. **Код-ревью на рантайм-риски:**
   - `PagedFeed` (`Core/Feeds.swift`): гонки `generation`, `hasMore`, дубликаты при `loadMore`; `loadingMore` не залипает при ошибке.
   - Экраны с `.id(...)` и пересозданием `@StateObject`: `HomeFeedPane`, `FilterFeedPane`, `BookmarksView`, `FeedView`, `ProfileListView`, `SearchView`.
   - Все `Task { … }` внутри View: не держат ли `self` после закрытия экрана, нет ли мутаций state не на MainActor.
   - `PlayerView`: утечка time-observer в `AVPlayerContainer.Coordinator`, повторный `loadCurrent` при смене серии, поведение при `iframe == true` (сейчас грузит `target.url`; можно `episode.url` как в Android), кнопка «Назад»/свайп.
   - `URLSession`/кэш: `ImageCache` (память 400 картинок), `Prefs.clearCache()` (чистит URLCache + ImageCache).
   - Приватные/удалённые сущности: `collection/{id}` code 3/4, `article/{id}` code 2 — сейчас показывают «Ошибка сервера (N)»; сделать человеческие сообщения.
   - Тёмная/светлая/глубокий чёрный: проверить контраст всех экранов, `AuthSheetHost`, `SettingsView`, `PlayerView` (всегда тёмный), `WebSheet`.
4. **Прогон на устройстве/симуляторе (если есть Mac):** сценарии из README + edge-cases: гость → вход посреди действия; 401 в середине сессии; пустые состояния; конец пагинации; ошибка сети (включить авиарежим); поворот в плеере; PiP; фон/возврат; смена темы; iPad; убийство приложения и повторный запуск (сессия, кэш, история поиска, прогресс).
5. **Отчёт:** завести `docs/QA_REPORT.md` (шаблон ниже) и починить всё critical/high до перехода к фичам.

### Шаблон `docs/QA_REPORT.md`

```
# QA report — <дата>, коммит <sha>, Xcode <ver>, устройство <...>
## Сборка
## Проверено (API / UI / сценарии)
## Найденные баги
| # | Severity | Экран/файл | Шаги | Факт | Ожидание | Статус |
## Исправлено в этой итерации
## Осталось / риски
```

---

## 2. Недопортированные фичи (по приоритету)

### 2.1 Смена иконки приложения (P1, просто) — ✅ сделано: `AppIconClassic/Dream/Rime`, переключение в «Настройки → Внешний вид → Иконка приложения»
Android: 4 иконки (`AppIconDefault` = night, `AppIconClassic`, `AppIconDream`, `AppIconRime`).
- Исходники в `docs/assets/`: `ic_launcher*.png` (192px) + `*_background.png`; векторные исходники в APK: `res/drawable/ic_launcher_{classic,night,dream,rime}_foreground.xml`, градиенты — `res/drawable/$ic_launcher_*_foreground__{0,1,2}.xml`, фоны: classic `#FFFFFF`, night `#212121`, dream/rime — background PNG. Собрать 1024×1024 PNG (1024 без альфы) для Classic/Dream/Rime (Default уже есть `AppIcon-1024.png`).
- В `project.yml`: `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES: AppIconClassic AppIconDream AppIconRime` (или `CFBundleAlternateIcons` в `info.properties`), иконки — отдельные `AppIcon*.appiconset`.
- UI: `SettingsView` → «Внешний вид» → «Иконка приложения» (Основная/Классика/Мечта/Иней) → `UIApplication.shared.setAlternateIconName(_:)` (проверять `supportsAlternateIcons`; на симуляторе может не работать — тест на устройстве). Сохранять выбор в `@AppStorage`.
- DoD: переключение работает после перезапуска, в Info.plist видны alternate icons, сборка зелёная.

### 2.2 QR-вход (P1, без внешних зависимостей) — ✅ сделано: `QRSignInView` + `QRApprovalView` (камера `DataScannerViewController`, фото, ссылка), все коды ошибок
Спека: `auth_profile.md` §1.7.
- Устройство A (без входа): `POST auth/qr/create` (form `device` = `"\(UIDevice.current.model)"` или `"iOS \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"`) → `{key, secret, pin, expires_in, poll_interval}`. Показать QR (CoreImage `CIFilter.qrCodeGenerator`, payload = `https://anixart-app.com/sign-in/qr?key=\(key)`), рядом pin. Поллинг `POST auth/qr/status` (form `key`, `secret`) каждые `poll_interval` сек: `status` 0 ждём, 1 сканирован, 2 подтверждён (`profile`, `profileToken` → `Session.saveAuth`), ошибки: code 2 истёк, 3 отклонён, 4 попытки, 6 rate limit. Таймер `expires_in`.
- Устройство B (с токеном): deep link `anixart://sign-in/qr?key=…` или `https://anixart.tv/sign-in/qr?key=…` → экран подтверждения с pin: `POST auth/qr/open` (form `key`), `POST auth/qr/confirm` (form `key`, `pin`), `POST auth/qr/decline` (form `key`).
- Точка входа: кнопка «Войти по QR» в `AuthView` (режим «Показать QR»), обработка deep link в `DeepLink.handle` + показ экрана в `MainShell`/`RootView`.
- DoD: полный цикл на двух устройствах/симуляторах (или create → status → confirm через curl), истёкший QR показывает понятное сообщение.

### 2.3 Вход через VK / Yandex / Google / Telegram (P2, зависит от ключей) — 🟡 частично: VK ID через `ASWebAuthenticationSession` + PKCE и `auth/vk` (вход и регистрация); Yandex/Google/Telegram скрыты — в APK нет пригодных для iOS ключей/redirect URI
Флаги доступности приходят в `GET config/urls` (`vk_auth_available`, `yandex_auth_available`, `google_auth_available`, `telegram_auth_available`) — показывать провайдера только если `true`.
- Эндпоинты: `POST auth/vk` (form `vkAccessToken`), `auth/yandex` (`yandexAccessToken`), `auth/google` (`googleIdToken`), `auth/telegram` (`telegramIdToken`); регистрация: те же пути + `login`, `email`, `X-Long-Code: 1`. Коды ответов и логику «нужна регистрация» смотреть в `presentation/auth/signup/*` и `AuthRepository` (декомпилированный APK; в репо его нет — дергать у владельца или повторить запросом).
- Ключи из APK: VK `client_id=51552953` (implicit: `https://oauth.vk.com/authorize?client_id=51552953&redirect_uri=https://oauth.vk.com/blank.html&response_type=token`), Yandex `client_id=a980f00536554180b4826f7daa76f060` (`https://oauth.yandex.ru/authorize?response_type=token&client_id=…`), redirect URI — уточнить по манифесту (`AuthActivity` deep links). Получать токен через `ASWebAuthenticationSession` (callback scheme `anixart://`), затем `auth/vk|yandex`.
- Google: нужен `googleIdToken` с аудиторией сервера — без GoogleService-Info.plist/CLIENT_ID из APK не сделать; если ключей нет — кнопку скрыть.
- Telegram: веб-виджет/`idToken` их домена `app1593901251-login.tg.dev` — если токен не добывается, кнопку скрыть.
- DoD: провайдеры с реальными ключами входят и регистрируются end-to-end; без ключей — скрыты, сборка зелёная.

### 2.4 Прямые ссылки из парсеров → нативный AVPlayer (P1 для Kodik, P2 остальное) — ✅ сделано: Kodik, AniLibria (+ page fallback), Sibnet, RuTube, Sovetromantica, Myvi, StudioMir, VK Video, Allvideo/CSST/secvideo; `ok.ru` и `my.mail.ru` — fallback в WKWebView
Спека: `release_player.md` §4.2 (и `assets`/строки из APK).
- **Kodik** (самый частый источник): для `episode.iframe && url.contains("kodik")` после `episode/target` вытащить `d`/`s`/`ip` (или взять ссылку из target), запросить `https://kodikres.com/api/video-links?p=56a768d08f43091901c44b54fe970049&link=<url>&d=<d>&s=<s>` (точный формат — в спеке §4.2) → карта качеств `{360,480,720,1080}` HLS → `AVURLAsset` с `AVURLAssetHTTPHeaderFieldsKey: ["Referer": origin, "User-Agent": …]` → `AVPlayer`.
- **VK Video**: анонимный токен `https://oauth.vk.com/oauth/get_anonym_token?client_id=51552953&client_secret=qgr0yWwXCrsxA1jnRtRX&device_id=<uuid>` → `https://api.vk.com/method/video.get?access_token=…&videos=<owner>_<id>_<hash>&v=5.131` (iOS UA) → m3u8.
- **RuTube**: `Referer: https://rutube.ru/` + поиск m3u8 в ответе; **Sibnet / Anilibria / StudioMir / Mail.ru / OK.ru / SovetRomantica** — по спеке §4.2 (где нужен UA/Referer/Cookie — положить в AVURLAsset).
- Интеграция в `PlayerView`: если ссылка получена — `AVPlayerContainer` (как сейчас для direct), иначе fallback `WKWebView`. Добавить выбор качества (AVPlayerItem с URL по качеству) и скорость (`player.rate`).
- DoD: для релиза 21054 (Kodik) и ещё 2-3 источников серия стартует в AVPlayer; при отказе парсера — без ошибки, открывается WebView; старые прямые ссылки работают.

### 2.5 Офлайн-загрузки (P2) — ✅ сделано: `DownloadStore` + `DownloadsView` (фон, MP4/HLS, Wi‑Fi-only, пауза/повтор, офлайн-плеер, `episode/target?download=true`)
- Скачать можно только то, что даёт прямой URL/HLS (после парсеров 2.4); иначе кнопка «Скачать» скрыта/неактивна с подсказкой.
- Реализация: `AVAssetDownloadURLSession` (HLS с шифрованием — `AVURLAsset` + `AVAssetDownloadTask`, хранение `AVAssetDownloadStorageManager`), для mp4 — `URLSession` download + перемещение в `Application Support/Downloads`. Очередь, прогресс, пауза/отмена, лимит «только по Wi-Fi» (`NWPathMonitor`), удаление одного/всех.
- Экран «Загрузки» (`Route.downloads`, кнопка в `SettingsView` → «Данные и память»): список (постер, релиз, серия, качество, размер, статус/прогресс), воспроизведение локального файла (`AVPlayer(url: localURL)`), удаление свайпом. Персистентность — JSON в Application Support.
- DoD: серия скачивается, играет в авиарежиме, удаляется, список переживает перезапуск; на iframe-only контенте честный отказ.

### 2.6 Редакторы статей и каналов (P3, большой объём) — ✅ сделано: `ArticleEditor`/`ChannelEditor`/`ArticleDraft`, `FeedDetail`, черновики, медиа и embed через editor.anixsekai.com
- Эндпоинты (`api_endpoints.txt`): `POST article/create/{c_id}`, `article/edit/{a_id}`, `article/delete/{a_id}`, `article/edit/pinned/{a_id}`; `POST channel/create`, `channel/edit/{c_id}`, `channel/delete/{c_id}`, `channel/avatar/upload/{c_id}`, `channel/cover/upload/{c_id}` (multipart), `channel/editor/available/all`, `article/suggestion/*`. Тела запросов — `request/articles/*`, `request/channels/*` (декомпилировать APK; часть в `api_endpoints.txt`).
- Формат `payload`: блоки `{id, type, name, data}` типов `paragraph, header, quote, delimiter, list, media, embed` (рендер уже есть в `ArticleView`).
- UI: простой блочный редактор (добавить/удалить/переместить блок, загрузка медиа), предпросмотр, черновик локально; канал: название/описание/аватар/обложка, приватность и т.п. Кнопки «Написать»/«Создать» в `FeedView` показывать, когда редактор готов (или вести в веб-редактор `https://editor.anixsekai.com/` через `WebSheet` как временный fallback).
- DoD: создание/редактирование/удаление записи и канала работают на живом аккаунте; черновик не теряется.

### 2.7 Значки и витрина профиля (P3) — ✅ сделано: `BadgesView`/`BadgeDetailSheet` (категории, витрина, установка/снятие, пин до 3); drag-reorder API есть, UI-сортировки нет
Спека: `auth_profile.md` §2.6.
- `GET profile/{id}/badge/list?recent=`, `profile/{id}/badge/list/{categoryId}/{page}`, `POST/GET profile/preference/badge/edit/{id}`, `badge/remove`, `badge/showcase/pin|unpin/{id}`, `badge/showcase/reorder` (`{"ids":[…]}`, максимум 3).
- UI: секция «Значки» в `ProfileView` (grid по редкости), bottom sheet с описанием/условиями, «Установить/Снять», пин на витрину, reorder.

### 2.8 Жалобы и модерация (P3) — ✅ сделано: `ReportView` для релиза/записи/канала/профиля/коллекции/серии/комментариев; `process` для модераторов не портирован
- `GET report/{kind}/reasons` (`release, profile, channel, collection, article, episode, comment/release, comment/article, comment/collection`), `POST report/{kind}` с `ReportRequest` (тело посмотреть в APK: `network/request/report/ReportRequest.java`), ответ `ReportResponse`.
- UI: «Пожаловаться» в меню релиза/профиля/канала/коллекции/записи/комментария → выбор причины + комментарий. Для модераторов — `POST {prefix}/comment/process/{id}` (диалог «Обработать»), `POST profile/process/{id}`.

### 2.9 Прочие расхождения (P3, по мере сил) — 🟡 частично: сделаны экспорт/импорт закладок, scoped search, приватность/аккаунт, история никнейма, здоровье, смена email, видео релиза/профиля, VLC, смена иконки; не сделаны редактирование комментариев, `process`-модерация, Torlook, Lottie, reorder значков
- Комментарии: редактирование своего (`POST {prefix}/comment/edit/{id}`, `CommentEditRequest {message, spoiler}`), выбор `replyToProfileId` при ответе, сортировка 1/2/3.
- История: удаление записи (`history/delete/{r_id}`) свайпом/меню на карточке.
- Закладки: экспорт/импорт (`export/bookmarks`, `import/bookmarks` + `import/status`) — file exporter/importer.
- Поиск: поиск по ленте/подписчикам канала/друзьям/коллекциям профиля (`search/feed`, `search/channel/{id}/subscribers`, `search/profile/friends`, `search/profileCollections`).
- Профиль: закреплённая секция (`profile/preference/section/edit`), приватность (counts/social/stats/friendRequests, инкогнито), выбор темы профиля (`themes/edit`), смена email (2 шага), здоровье аккаунта, история никнейма, роли.
- Каналы: подписчики, права, блоки, мьюты, «каналы без уведомлений», редактор.
- Статьи: голоса, репосты, предложения, закрепление, скрытие/мьют, «пожаловаться».
- Релиз: блок «Видео» (`/video/release/{id}` — видео-баннеры, YouTube-embed через `WKWebView`, «Отправить заявку»), «Стриминговые платформы» (`release/streaming/platform/{id}`), Torlook (низкий приоритет, парсинг сайта).
- Плеер: внешний плеер (VLC: `vlc-x-callback://x-callback-url/stream?url=…`), Lottie-подобная анимация сплэша (`res/raw/logo.json` из APK), «Продолжить просмотр» в шапке (последний просмотренный релиз из локального прогресса/истории).
- Реклама/аналитика/APNs: **не портировать** (Yandex Ads/AppMetrica — Android-ключи и лишние SDK; push требует поддержки APNs на сервере Anixart). Зафиксировать в README.

---

## 3. Протокол проверки каждой задачи

1. **Сборка:** push → дождаться `success`, `0 error` в `build.log`; IPA обновился в релизе `build`.
2. **Контракт:** для новых эндпоинтов — живой запрос (curl/python) и сверка полей с кодом; результат — в `QA_REPORT.md`.
3. **UI:** сценарий на устройстве/симуляторе; скриншоты/шаги в отчёт. Проверять: гость/авторизованный, тёмная/светлая/глубокий чёрный, iPhone + iPad, длинные списки (пагинация до конца), пустые/ошибочные состояния, отсутствие сети, поворот, возврат назад без потери состояния.
4. **Регрессии:** хотя бы раз пройти чек-лист затронутых экранов + `ReleaseView`, `PlayerView`, `AuthView` (если менялись `Session`/`APIClient`).
5. **Документация:** обновить `README.md` (что добавлено/скрыто), `BACKLOG.md` (отметить сделанное), `QA_REPORT.md`.

## 4. Definition of Done

- Фича работает end-to-end на живом API или корректно скрыта, если для неё нет ключей/поддержки сервера.
- Нет заглушек, TODO и «Ошибка сервера» в штатных сценариях.
- Сборка зелёная, IPA в релизе `build` соответствует `main`.
- Отчёт в `docs/QA_REPORT.md` с датой, коммитом, списком проверок и исправлений.

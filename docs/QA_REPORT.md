# QA report — 25.12.2026, ветка `main`, Xcode 16.4 (macos-15), сборка unsigned arm64

Коммиты итерации: `1058b17`, `b3af2e0` (WIP GPT) → `1262357`, `d02cb4d`, `e1bb644`, `4bbae7d`, `c0ee023` (+ этот документ).

## Сборка

- GitHub Actions, workflow `Build IPA`, `runs-on: macos-15`, `CODE_SIGNING_ALLOWED=NO`.
- Артефакты релиза **build**: `AnixArt-11.2-unsigned.ipa` (arm64, `com.swiftsoft.anixart`, 11.2 / 26122510), `build.log`.
- Проверка IPA: zip `Payload/AnixArt.app`, Mach-O `arm64`, Info.plist с `CFBundleIcons` (основная + `AppIconClassic`, `AppIconDream`, `AppIconRime`), `NSCameraUsageDescription`, схема `anixart://` и `vk54701760`.
- Замечание по CI: раннеры `macos-15` периодически простаивают в очереди; задача, не взятая раннером за 15 минут, отменяется GitHub автоматически (наблюдалось 3 раза). Сборка считается только по зелёному run.

## Проверено

- **Итог:** run `51833131268` и `51833227411` (`workflow_dispatch`, `0f91614`) — `success`; `** BUILD SUCCEEDED **`, 0 ошибок, 0 предупреждений компилятора (только служебное appintents-примечание).
- **IPA:** 6 217 911 байт. Проверено: zip цел; `Payload/AnixArt.app/AnixArt` — thin Mach-O arm64 (`0xfeedfacf`, cputype 16777228); Info.plist: `com.swiftsoft.anixart` 11.2 (26122510), `MinimumOSVersion` 16.0, `NSCameraUsageDescription`, `CFBundleIcons` с альтернативами `AppIconClassic`/`AppIconDream`/`AppIconRime`, схемы `anixart` и `vk54701760`.
- **Файлы:** `AnixArt-iOS/ipa/AnixArt-11.2-unsigned.ipa` и `AnixArt-11.2-unsigned.ipa` в корне рабочей папки; релиз `build` репозитория `uikoll/anixart-ios`.
- **CI-замечание:** раннеры `macos-15` периодически простаивают; задача, не взятая за 15 минут, отменяется GitHub автоматически. Перед финальной сборкой очередь была перезапущена через `workflow_dispatch`.


### Живой API (curl/powershell, 25.12.2026)
- `POST auth/qr/create` (form `device`) → `{code:0, key, secret, pin(4), expires_in:600, poll_interval:3}`.
- `GET config/urls?version_code=26122510&is_beta=false` → `vk_auth_available=true`, `yandex_auth_available=true`, `google_auth_available=true`, `telegram_auth_available=true` (реализован только VK ID; Yandex/Google/Telegram скрыты — нет ключей/redirect URI).
- `GET release/1256` → `video_banners[]` без поля `id` (`name,image,value,action_id,is_new`), `video/release/1256/category/0/0` → `code:1` (категория 0 невалидна, «все видео» — без категории).
- `GET profile/1/badge/list` → `sections` содержит `{id:2,title:"События",count:4}` и `{id:0,title:"",count:3}`; `profile/1/badge/list/0/0` возвращает 3 значка.
- `POST auth/vk` с невалидным токеном → `{code:2, profile:null}` без `message`.
- Сверка контрактов с декомпилированным APK (`network/api/*.java`, `network/request/**`, `network/response/**`): бейджи, health/enforcement, приватность/темы/секция, смена email, экспорт/импорт закладок, scoped search, editor (channel/available, article payload `@JsonRawValue`, embed `/embed/{service}`), article/event (`type`, `entry_point`, `articles`), article/suggestion/*, channel manage (permission/block), канал create/edit/upload/delete.

### Код (ревью + аудит саб-агентами)
Проверены все файлы, изменённые WIP-коммитом, и новые файлы расширений; контракты сверялись с `docs/specs/*.md` и jadx-декомпиляцией APK.

## Найденные баги и исправления

| # | Severity | Файл | Проблема | Исправление |
|---|---|---|---|---|
| 1 | critical (compile) | Navigation.swift, CommentsView.swift | WIP не компилировался: отсутствовали `ReportView`, `BadgesView`, `AccountOptionsView`, `BookmarkFilesView`, `VideoLibrary`, `CommentVotesView`, `AccountActivity`, `ScopedSearch`, `ReleaseMedia`; `RepliesView` без 3-го аргумента | Добавлены модели/API/экраны; `RepliesView(kind:commentId:targetId:)`; маршрут `Route.replies(CommentKind, Int, Int)` |
| 2 | critical (compile) | EpisodeStreams.swift | AniLibria `else` вызывал старую сигнатуру `fallbackHtml(stream:)` без `await` | `return await fallbackHtml(url, fetch: referer:)` |
| 3 | critical (compile) | AccountActivity.swift | сравнение `Int > TimeInterval` в карточке статуса | `let now = Int(Date().timeIntervalSince1970)` |
| 4 | critical (compile) | EpisodeStreams.swift | `fetch(url, pageReferer, "GET", [:])` без ярлыков внутри `resolve` | `fetch(url, referer: pageReferer)` |
| 5 | high | EpisodeStreams.swift (Kodik) | партнёр из query/Info.plist (`KodikPartnerID` отсутствует) → всегда `[]`; ссылка не по spec | Партнёр по умолчанию `56a768d08f43091901c44b54fe970049`; `link` = URL до `?d=` без хвоста, `https://`→`//`, `&d=<rest>` + подпись |
| 6 | high | EpisodeStreams.swift | не было Referer/UA Chrome у AVURLAsset (403 у источников) | `EpisodeStream.assetOptions`: `AVURLAssetHTTPHeaderFieldsKey`/`AVURLAssetHTTPUserAgentKey`, Referer, `AVURLAssetAllowsCellularAccessKey` (строковые ключи — работают на всех SDK) |
| 7 | high | DownloadStore.swift | `episode/target` без `download=true` → сервер не проверял ограничения (коды 2/3) | `episodeDownloadTarget(...?download=true)`, сообщения по кодам 2/3 |
| 8 | high | DownloadStore.swift | гонка `restore()`: завершённые в фоне задачи отменялись и перекачивались, результат терялся | пауза 700 мс перед сверкой, чтобы делегаты успели доставить события; при ошибке чтения индекса задачи не отменяются |
| 9 | medium | DownloadStore.swift | `@available(iOS 18.0, *)` на `assetDownloadTask(_:willDownloadTo:)` (iOS 16/17 не видели путь HLS) | аннотация убрана; путь HLS пишется и в `didFinishDownloadingTo` |
| 10 | medium | DownloadStore.swift | повреждённый/старый `index.json` → `items=[]`, затем `persist()` затирал индекс, задачи отменялись | файл уводится в `index.corrupt.json`, `loadFailed` блокирует persist/отмену; терпимый `init(from:)` с значениями по умолчанию |
| 11 | medium | DownloadStore.swift | восстановленная загрузка искала поток только по точной метке (`"720p"` vs `"MP4"`/`"Авто · HLS"`) | fallback: тот же тип (HLS/MP4) → любой первый поток |
| 12 | medium | PlayerView.swift | fallback на iframe-страницу только при `APIError.network` | при любой ошибке `episode/target` для `ep.iframe` играет страницу источника |
| 13 | medium | PlayerView.swift | `WebPlayerView`: не было `WKUIDelegate`, ограничения навигации, обработки `webContentProcessDidTerminate`, Referer, AVAudioSession | добавлены `uiDelegate`, политика навигации (внешние ссылки — в систему), `createWebViewWith` (same-host — в том же webView), Referer, аудиосессия `.playback` |
| 14 | medium | ArticleDraft.swift | `payload` отправлялся строкой (двойная сериализация), Android шлёт raw JSON (`@JsonRawValue`) | `body["payload"] = payload` |
| 15 | medium | ArticleDraft.swift | embed-ссылка: путь `/embed` без сервиса, нет поля `service` | `/embed/{link|youtube}`, `data["service"]`, проверка длины/схемы, 401 → `unauthorized` |
| 16 | medium | AnixartAPI.swift, FeedViews.swift | `article/event`: тело `{articleId, type:"hit"}` не по контракту, вызов отсутствовал | `{type, entry_point, articles:[...]}`; вызов `READ/ARTICLE` после загрузки записи |
| 17 | medium | ArticleDraft.swift | `text_length`/`caption_length`/`valid` считались по неэкранированному тексту | длины по `escapedPostText` |
| 18 | medium | AuthView.swift | после восстановления пароля старые `restoreStep/hash/data` оставались при смене режима → OTP для старой почты с новым логином | `resetRestore()` при смене режима и по «Забыли пароль?» |
| 19 | medium | AuthView.swift | коды `auth/restore/resend` (2/3/4) и `auth/restore/verify` (2–6, `attempts_left`) терялись в `check()` | сырой `postForm`, явные сообщения, «Осталось попыток: N» |
| 20 | medium | BadgesView.swift | раздел `id=0` («Прочие») отбрасывался; гонка переключения секций (B отбрасывался, приходил ответ A) | раздел 0 сохраняется с названием «Прочие»; токен запроса + `sectionShownFor`, устаревшие ответы отбрасываются |
| 21 | medium | ReleaseMedia.swift | синтетическая категория `id=0` вела на `video/release/{id}/category/0/{page}` → `code:1` | категория 0 нормализуется в `nil` («Все») |
| 22 | medium | FeedDetail.swift | список `FeedDetailResults` не обновлялся по `.feedContentChanged`, права канала не перечитывались | подписка на уведомление, `loadChannel()` в task/refresh/onChange |
| 23 | medium | ArticleEditor.swift | открытие редактора сразу сохраняло «черновик»; после 401 editor-сервиса загрузка блокировалась до переоткрытия | `baseline` для сравнения; `refreshMediaToken()` и повтор загрузки при 401 |
| 24 | medium | FeedViews.swift | `PagedArticlesView`/`ChannelArticlesFeed` не показывали ошибку/повтор `loadMore` | `PageFooter(feed:)`, начальный `LoadingView` |
| 25 | medium | ExtrasModels.swift, ReleaseMedia.swift | `VideoBanner.id = 0` у всех баннеров → дубли id в `ForEach` | производный `id` из `actionId|value|name|image` |
| 26 | low | EpisodeStreams.swift | AniLibria без page-fallback; Sibnet — один HEAD/первый `src`; RuTube считал live любой непустой `hls`; StudioMir мог взять чужую серию; в blocked не было `anilibria.one` | page-fallback `"sN"…"file"`, перебор источников + HEAD/GET через `bytes(for:)`, проверка непустого `hls`, убран `?? tsm.first`, добавлен хост |
| 27 | low | QRAuth.swift | `expires_in`/`poll_interval` без дефолтов/клэмпа по спеке; ошибка запуска камеры показывалась как «не удалось распознать код» | дефолты 600/3, clamp ≥2; отдельный `failed`-колбэк сканера |
| 28 | low | FeedDetail.swift | причина блокировки не проверялась на 5…250 символов | `reasonValid`, подсказка, disabled |
| 29 | low | ArticleDraft.swift | `PostBlock` из блока без `id` публиковался без `id` | синтезированный `id` пишется в `original` |
| 30 | low | FeedViews.swift | «Свежее» показывало пустое состояние «нет подписок»; неизвестный блок статьи исчезал | тексты по вкладке; заглушка «Неподдерживаемый блок» |
| 31 | low | AccountActivity.swift | «Есть ограничения» навсегда после исторического бана; «Обжаловать» показывалось при `appeal_type=NOT_AVAILABLE` | статус по активным срокам (`last_ban_expires`, мут, приостановка); парсинг `appeal_type`, проверка статуса обжалования |
| 32 | low | FeedViews.swift | лайк статьи не обновлял карточки ленты | пост `.feedContentChanged` после голоса |
| 33 | low | AuthView.swift (проверено) | ветка `code == 2` у соц-входа ошибочно считалась мёртвой | ветка стоит до `check(j)` — оставлено как есть |
| 34 | low | EpisodeStreams.swift | `ok.ru` и `my.mail.ru` не парсятся | осознанно оставлено: fallback в WKWebView (см. риски) |

## Осталось / риски

- **OAuth Yandex/Google/Telegram**: ключей/redirect URI для iOS в APK нет; кнопки скрыты (VK ID и QR работают).
- **Universal links** (`https://anixart.tv/...`): для доставки в приложение нужны подписанная сборка с `com.apple.developer.associated-domains` и AASA-файл на доменах; в неподписанной сборке работают `anixart://` и переходы внутри приложения.
- **Парсеры**: `ok.ru`, `my.mail.ru` открываются в WKWebView; `myvi`, `studiomir`, `sovetromantica` — best-effort по HTML (при провале WKWebView).
- **Не портировано**: Torlook, AnixPlayer, Lottie-анимации, редактирование комментариев, `process`-модерация, drag-reorder значков (API есть), «Продолжить просмотр» в шапке.
- **Проверка на устройстве** не выполнялась (нет macOS/устройства в среде): проверка — зелёная сборка, сверка контрактов с APK и живым API, ревью и два независимых аудита саб-агентами.

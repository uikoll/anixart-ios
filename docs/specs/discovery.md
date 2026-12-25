# AnixArt 11.2 (build 26122510) — Content Discovery Spec (Home / Discover / Catalog / Search / Schedule / Feed / Notifications / Related / Videos / Articles)

Source: decompiled `com.swiftsoft.anixartd` (jadx) + live probes against `https://api-s.anixsekai.com/` (anonymous, Dec 2026). All JSON key spellings below are the real wire names (Jackson + Kotlin property names; `@JsonProperty` renames only camelCase-annotated getters).

## 0. Conventions

- Base URL: `https://api-s.anixsekai.com/` (paths below are relative). Header used by app: `User-Agent: AnixArtApp/11.2-26122510 (Android 16; SDK 36; arm64-v8a; samsung SM-S918B; ru)`.
- `token` is always a **query parameter** (`?token=<session or empty>`), even on POSTs. Empty token = anonymous.
- All responses are HTTP 200 JSON with a `code` field (`Response`): `0` = success, `1` = failed, `401` = invalid token / auth required, `402` = banned, `403` = perm banned. **Never rely on HTTP status.** Anonymous calls to auth-only endpoints returned `{"code":401}` (search favorites/history/favoriteCollections returned an **empty body** with HTTP 200).
- Pagination wrapper `PageableResponse<T>`: `{ "code":0, "content":[T], "total_count":long, "total_page_count":int, "current_page":int }`. `page` path param is **0-based**. App pages are 25 items; "has more" is decided by `content.count >= 25` for filter/home/recommendations/watching/search/feed/notifications (and all other `PageableResponse` lists). For `collection/all` the real `total_count`/`total_page_count`/`current_page` are returned (e.g. 151241 / 6049 / 0). For `filter/*` and `related/*` anonymous responses report `total_count == content.count` (25) and `total_page_count == 0`, so do not use totals there.
- Jackson uses plain Kotlin property names (no snake_case strategy); only properties annotated with `@JsonProperty` differ from camelCase. Request/response key names below are exact.
- Enums (e.g. `ArticleEventRequest.Type`) serialize as enum names (`"VIEW"`, `"OPEN"`, `"READ"`).

---

## 1. Home tab («Главная»)

Bottom nav (`res/menu/bottom.xml`): `tab_home` Главная, `tab_discover` Обзор, `tab_bookmarks` Закладки, `tab_feed` Лента, floating `tab_search` Поиск (opens search for current tab).

`HomeFragment` = pager of **9 tabs** (`HomeFragment.IlIlI1l1II(int)`), tab 0 = `CustomFilterTabFragment`, tabs 1..8 = `HomeTabFragment`. Each `HomeTabFragment` loads a `POST filter/{page}` feed:

| tab | title (ru) | category_id | status_id | country |
|---|---|---|---|---|
| 0 | «Моя вкладка» / custom name | from local `CustomFilter` | from `CustomFilter` | from `CustomFilter` |
| 1 | Аниме | null | null | `"Япония"` |
| 2 | Дунхуа | null | null | `"Китай"` |
| 3 | Последнее | null | null | null |
| 4 | Онгоинги | null | `2` | null |
| 5 | Анонсы | null | `3` | null |
| 6 | Завершенные | null | `1` | null |
| 7 | Фильмы | `2` | null | null |
| 8 | OVA | `3` | null | null |

Default selected tab index = persisted prefs value (`HomeFragment.Il1ll1()`, default 0); tab 0 is only available when a custom filter exists (`lI1II1Ill1(0) == false` if no `CustomFilter` row), so the pager falls back to tab 1.

**Request (HomeTabPresenter):**
`POST filter/{page}?extended_mode=true&token=`
Body = `FilterRequest` (all keys serialized by app, nulls included; server also accepts omitted keys):
```json
{"category_id":null,"status_id":2,"start_year":null,"end_year":null,"studio":null,"source":null,
 "episodes_from":null,"episodes_to":null,"sort":0,"country":null,"season":null,
 "episode_duration_from":null,"episode_duration_to":null,"genres":[],"profile_list_exclusions":[],
 "types":[],"age_ratings":[],"is_genres_exclude_mode_enabled":false,"genres_mode":null}
```
- `sort` default `0` (date added/updated desc). For tab 0 `CustomFilterTabPresenter` builds the body from the single-room-table `CustomFilter`; if no custom filter exists → `new FilterRequest()` (sort 0, empty lists).
- `HomeRepository`: `filter(page, filterRequest, extended_mode = true, token)`. `FilterRepository` (used by custom filter tab, Filtered screen, Top) also hardcodes `extended_mode = true`.
- Live probe: `{}`/`{"sort":0}` → 25 releases per page; page 0,1,2 give different sets; `{"country":"Япония"}`, `{"status_id":2}`, `{"category_id":2}` work with exactly these values; `total_count`=25, `total_page_count`=0, `current_page`=0 for anonymous.
- Pagination: `HomeTabState.page` starts 0; `EndlessRecyclerViewScrollListener` does `page++` then reloads; duplicate loads blocked while a request is in flight; next page requested until `content.count < 25`.
- Other Home content: bulletins `GET config/bulletins?version_code=26122510&is_beta=false&token=` → `{code, bulletins:[...], refresh_seconds}` (empty list live); continue-watching banner from local Room DB (`LastWatchedEpisode`) + `episode/watched` sync; grid/list layout from prefs (`view_type`, `grid_columns`), items are `Release` cards.

---

## 2. Discover tab («Обзор»)

`DiscoverFragment` (`fragment_discover.xml`): Interesting banners → super-menu → Watching now → Discussing today → Collections of the week → Recommendations → Comments of the week.

**Hub:** `GET discover/hub?recommendations_previous_page={int}&collections_previous_page={int}&token=`
- Initial call: both `-1`. Store returned `recommendations_page` and `collections_page` in state and pass them on next hub load (pull-to-refresh).
- Response (`DiscoverHubResponse extends Response`), live anonymous values in brackets:
  - `code` (0)
  - `interesting`: `[Interesting]` [16] — banners
  - `recommendations`: `[Release]` [0 anonymous; auth only]
  - `recommendations_page`: Int [-1 anonymous] — `< 0` means no recommendations (hide block)
  - `watching`: `[Release]` [25]
  - `discussing`: `[Release]` [5]
  - `collections`: `[Collection]` [25]
  - `collections_page`: Int [14]
  - `collections_page_count`: Int [15]
  - `comments`: `[ReleaseComment]` [10]
- Client-side processing (`DiscoverPresenter` + `l111llI1I`): `recommendationsShown = isAuthorized && recommendations_page >= 0`; `collections` is **shuffled** when `collections_page_count > 1` (otherwise kept in server order); `recommendations` is **always shuffled**; `watching`, `discussing`, `comments`, `interesting` kept in order. Block hidden if list empty.
- `Interesting`: `{id, title, description, image, type, action, image_animation, is_hidden}` (`image_animation` optional mp4 URL; `@id` ignored). Click behavior (`onInterest(id, type, action)`):
  - `type == 1` → release; `action` = release id as string
  - `type == 2` → open external URL in browser (`action` = URL)
  - `type == 3` → collection; `action` = collection id as string
  - `is_hidden == true` banners are skipped.
- `watching`: list of currently airing releases (server-computed). More: `POST discover/watching/{page}?token=` (no body) → `PageableResponse<Release>`; plain pages 0,1,2… while `content.count >= 25`. Block header "Смотрят сейчас" has "more" action when initial list ≥ 25.
- `recommendations`: more: `POST discover/recommendations/{page}?previous_page={prev}&token=` (no body) → `PageableResponse<Release>`. Auth required. Page walk (`Pagination`): first response sets `totalPageCount = total_page_count`, `current = current_page`, marks it visited; next request uses `previous_page = current`, and `page = (current+1) % total_page_count` skipping already-visited pages (falls back to first unvisited); resets on refresh. Block header opens `RecommendationFragment`; "more" shown when list ≥ 25. Auth only: anonymous returns empty.
- `collections` block header opens `CollectionListFragment` (see §2.1).
- `discussing` (max 5 releases, header "Обсуждаемое сегодня") and `comments` (max 10 `ReleaseComment`, header "Комментарии недели") are fixed, non-paginated from hub. Comment click → replies screen (`releaseId`, `commentId`, `parentCommentId`). Comment card profile click → profile.
- Super menu (built **locally**, not from API; `SuperMenu(id, title, icon, newDot)`): id 0 «Популярное» → TopFragment; 1 «Расписание» → ScheduleFragment; 2 «Коллекции» → CollectionListFragment (shows "new" dot while the persisted "collections seen" prefs boolean is false; set to true on opening); 3 «Фильтр» → FilterFragment; 4 «Рандом» → ReleaseFragment random (`GET release/random?extended_mode=true&token=`).
- TopFragment tabs: 0 Онгоинги (`status_id=2`, plus `episodes_from=1, episodes_to=48`), 1 Завершенные (`status_id=1`), 2 Фильмы (`category_id=2`), 3 OVA (`category_id=3`); each sends `POST filter/{page}?extended_mode=true` with `sort=3` (popular desc).

### 2.1 Collections list (from Discover → Коллекции) — supporting
- `GET collection/hub?token=` → `{code, weekly:[Collection], my:[Collection], recommended:[Collection], my_count:long}` (weekly 10 live; `my`/`recommended` require auth). Screen: "Популярные за неделю" (weekly), "Созданные вами" (`my`, needs auth, `my_count`), "Под ваш вкус" (`recommended`, auth).
- `GET collection/all/{page}?previous_page={prev}&where=1&sort={sort}&token=` → `PageableResponse<Collection>`; `previous_page` = page requested before (start `-1`); `sort`: `1` popular all-time, `2` popular year, `3` popular season (default), `5` recent, `6` random (allowed set {1,2,3,5,6}, 4 unused). Live: sort=3 → total_count 2597 / 103 pages; sort=1,5,6 → 151241 / 6049 pages; random uses `previous_page` on the server.
- `GET collection/{id}?token=` → `{code, collection: Collection, watching_count, plan_count, completed_count, hold_on_count, dropped_count}`; `GET collection/{id}/releases/{page}?token=` → `PageableResponse<Release>`.
- Collection object: `{id, title, description, image, cover_animation?, creator?: Profile, releases?: [Release], releases_preview: [{id, image}], release_count, is_private, is_deleted, creation_date, last_update_date, comment_count, favorites_count, is_favorite}` (search result items omit `creator` and return `creator_id` instead; `watched_count`/`has_release` appear only in release-context lists).

---

## 3. Catalog / Filter (`FilterApi`, `FilterRequest`, `FilterFragment`)

`POST filter/{page}?extended_mode=true&token=`, body `FilterRequest`, response `PageableResponse<Release>`. `extended_mode` is `true` in every caller (HomeRepository, FilterRepository); nullable Boolean in API.

### 3.1 FilterRequest — exact wire keys (from `@JsonProperty`)
| key | type | meaning |
|---|---|---|
| `category_id` | Long? | 1 Сериал, 2 Полнометражный фильм, 3 OVA, 4 Дорама (0/absent = any) |
| `status_id` | Long? | 1 Вышел, 2 Выходит, 3 Анонс (4 → empty live) |
| `start_year`, `end_year` | Int? | year range inclusive (e.g. 2010..2012) |
| `studio` | String? | studio name, e.g. `"Madhouse Studios"` (free text allowed) |
| `source` | String? | source label, e.g. `"Оригинал"`, `"Манга"`, `"Музыка"` (in release JSON values are lowercase e.g. `"манга"`) |
| `episodes_from`, `episodes_to` | Int? | episode count range |
| `sort` | Int (default 0) | see below |
| `country` | String? | localized name: `"Япония"`, `"Китай"`, `"Южная Корея"` (English `"Japan"` → 0 results) |
| `season` | Int? | 1 Зима, 2 Весна, 3 Лето, 4 Осень |
| `episode_duration_from`, `episode_duration_to` | Int? | minutes |
| `genres` | [String] | lowercase Russian names from local array (list in §10.1) |
| `genres_mode` | Int? | 0 ALL (release must have all), 1 ANY, 2 EXCLUDE |
| `is_genres_exclude_mode_enabled` | Bool | legacy mirror of `genres_mode == 2` |
| `profile_list_exclusions` | [Int] | exclude releases already in my lists: 0 Избранное, 1 Смотрю, 2 В планах, 3 Просмотрено, 4 Отложено, 5 Брошено |
| `types` | [Long] | voice-over type ids (from `GET type/all` → `Type.id`) |
| `age_ratings` | [Int] | 1=`0+`, 2=`6+`, 3=`12+`, 4=`16+`, 5=`18+` |

`sort` constants (`FilterRequest`): `0` = SORT_DATE_UPDATE_DESC, `1` = GRADE_DESC, `2` = YEAR_DESC, `3` = POPULAR_DESC, `4` = DATE_UPDATE_ASC, `5` = GRADE_ASC, `6` = YEAR_ASC, `7` = POPULAR_ASC.

### 3.2 Filter screen data sources (all local except types)
`FilterFragment` reads (`res/values/arrays.xml`): `categories`, `statuses`, `studios`, `sources`, `episodes`, `sort`, `countries`, `seasons`, `episodeDurations`, `genres`, `profile_lists`, `ageRatings`; types come from `GET type/all?token=` (`TypeRepository.types()`), displayed by `Type.name`.
- `categories` = `["Неважно","Сериал","Полнометражный фильм","OVA","Дорама"]` → index is sent as `category_id` (0 = null).
- `statuses` = `["Неважно","Вышел","Выходит","Анонс"]` → index = `status_id` (0 = null).
- `countries` = `["Неважно","Япония","Китай","Южная Корея"]` → selected index>0 sends the **string** (not index).
- `seasons` = `["Неважно","Зима","Весна","Лето","Осень"]` → index (0 = null).
- `episodes` = `["Неважно","От 1 до 12","От 13 до 25","От 26 до 100","Больше 100"]` → 1: `episodes_from=0,episodes_to=12`; 2: `13..25`; 3: `26..100`; 4: `episodes_from=100` (to omitted/null).
- `episodeDurations` = `["Неважно","До 10 минут","До 30 минут","Более 30 минут"]` → 1: `1..10`; 2: `11..30`; 3: `from=31` (to null).
- `sort` array label order vs value: index0 `▼date`→0, 1 `▲date`→4, 2 `▼rating`→1, 3 `▲rating`→5, 4 `▼year`→2, 5 `▲year`→6, 6 `▼popular`→3, 7 `▲popular`→7.
- `ageRatings` = `["0+","6+","12+","16+","18+"]` → checkbox index i sends value `i+1`.
- `genres`: flat list including two non-selectable headers `"@Аудитория"`, `"@Тематика"` (see §10.1). Selected names sent verbatim (lowercase).
- `profile_lists` order = 0..5 above; sent as ints in `profile_list_exclusions`.
- `sources` = `["Неважно","Оригинал","Манга","Веб-манга","Енкома","Ранобэ","Новелла","Веб-новелла","Игра","Визуальная новелла","Карточная игра","Книга","Книга с картинками","Музыка","Радио","Более одного","Другое"]` → index>0 sends string.
- `studios`: 173 items (`"Неважно"` + 172 studio names, e.g. A-1 Pictures, MAPPA, Ufotable, Wit Studio…), index>0 sends string; free-form text is accepted by API.

**Flow:** `FilterFragment` (opened from Discover super-menu or Search's filter button) edits a `CustomFilter`; confirming opens `FilteredFragment`, whose `FilteredPresenter` converts the filter to `FilterRequest` exactly as above and calls `POST filter/{page}?extended_mode=true&token=` (same mapping; infinite scroll, 25/page). From the Home tab 0 the same filter is persisted into the Room `CustomFilter` row and used by the custom-filter home tab. Custom filter defaults: genres matching mode UI default = 1 (ANY); legacy DB rows with `genresMatchingMode==0 && isGenresExcludeModeEnabled` are converted to 2.

---

## 4. Search

All search endpoints are `POST search/<kind>/{page}?token=` with a JSON body. Search is entered from the bottom-bar search button (context-dependent: releases by default, or favorites/history/profile-list/bookmarks/channel subscribers variants). Screen title/hint per fragment: Релизы «Поиск аниме», Коллекции «Поиск коллекций», Каналы «Поиск каналов»/«Поиск блогов» (is_blog), Пользователи «Поиск пользователей», Лента «Поиск записей и блогов», etc.

### 4.1 Request bodies
- `SearchRequest` (releases, collections, profiles, feed, collection/profile variants): `{"query": String, "searchBy": Int}` — **camelCase** `searchBy` (no annotation). `searchBy` default 0.
- `ChannelsSearchRequest`: `{"query": String?, "permission": Int?, "is_blog": Bool?, "is_subscribed": Bool?}` (annotated snake for the two bools). Live: `{"query":"атака"}` → 3 channels; `{"query":"","is_blog":true}` → 25 blogs of 731; `{"query":"","is_blog":false}` → 25 channels of 127; passing `"permission":0` filtered everything out (`total 0`), so only send `permission` when explicitly filtering by a known permission level (it is not "any").
- `ArticlesSearchRequest`: `{"channel_id": Long, "query": String}` (channel_id annotated; used only inside a channel: `search/articles/{page}`).

### 4.2 `searchBy` meaning (release search; probed live)
| value | searched field | probe evidence |
|---|---|---|
| 0 | title (and matches franchise/related) | "атака" → 25 releases + related "Атака титанов" |
| 1 | studio | "Madhouse"/"Wit Studio"/"MAPPA" → 25 releases of that studio |
| 2 | director | "Кодзина"/"Кодзина Хироси" → 5 releases; "Madhouse Studios" → 0 |
| 3 | author (original author) | "Тогаси Ёсихиро" → 11 Hunter×Hunter releases; "Кодзина Хироси" → 0 |
| 4 | source | "Музыка" → 25 releases (source match) |
| 5 | genre (from release details genre links) | always returned empty list for every genre in probes (both with and without API-Version) — server-side effectively non-functional/anonymous-empty; UI still sends it on genre tap |

These correspond to clickable rows of the release details block (`ReleaseDetailsModel` / `ReleaseFragment.onDetailLink(kind, text)` → MainActivity opens `ReleaseSearchFragment` with `SEARCH_BY=kind`): kind 5 = Жанры (genres list split by `, `), 1 = Студия, 2 = Режиссёр, 3 = Автор оригинала, 4 = Первоисточник (source; split by `, `).

### 4.3 `search/releases/{page}` — **API-Version header**
```
POST search/releases/{page}?token=
Header: API-Version: v2
Body: {"query":"атака","searchBy":0}
```
- **With** `API-Version: v2` → `ReleaseSearchResponse`: `{"code":0, "related": Related|null, "releases":[Release]}`. `related` is returned only on page 0 (null on later pages / when no franchise match). `Related` = `{id, name, description, image, images:[String], name_ru, release_count}`. `releaseSearchListener` also has related-click → `RelatedFragment(id=related.id)`.
- **Without** the header → old `PageableResponse<Release>` shape (`code, content, total_count, total_page_count, current_page`), no `related`. App always sends `"v2"`.
- UI list when `related != null && page == 0 && releases non-empty`: first a franchise card (`SearchRelatedModel`), then section header «Другие результаты» (`result_of_search_other`), then the release rows/cards. When `related == null`/empty releases, just results or empty state.
- Page size 25; more pages while previous page had 25 items; query and searchBy are kept in `SearchState.I111lllIlI` / `Il1lIll1II`.

### 4.4 Other search endpoints & response shapes
| endpoint | body | response |
|---|---|---|
| `POST search/collections/{page}?token=` | SearchRequest | `PageableResponse<Collection>` (items: `id,title,description,image,release_count,releases_preview[{id,image}],cover_animation,favorites_count,creation_date,last_update_date,is_deleted,creator_id,is_favorite,is_private`) |
| `POST search/favoriteCollections/{page}?token=` | SearchRequest | `PageableResponse<Collection>` (auth; empty body anonymous) |
| `POST search/profileCollections/{p_id}/{page}?token=&release_id={Long?}` | SearchRequest | `PageableResponse<Collection>` |
| `POST search/channels/{page}?token=` | ChannelsSearchRequest | `PageableResponse<Channel>` |
| `POST search/channel/{c_id}/subscribers/{page}?token=` | SearchRequest | `PageableResponse<ChannelProfile>` |
| `POST search/profiles/{page}?token=` | SearchRequest | `PageableResponse<Profile>` (card: `id, login, avatar, badge_url, badge_id, is_online, is_verified, is_sponsor, badge_name, badge_type`) |
| `POST search/profile/friends/{p_id}/{page}?token=` | SearchRequest | `PageableResponse<Profile>` |
| `POST search/articles/{page}?token=` | ArticlesSearchRequest | `PageableResponse<Article>` (live with channel_id=1: 25 of 1945) |
| `POST search/feed/{page}?token=` | SearchRequest | `FeedSearchResponse` = `{code, tags: PageableResponse<String>, channels: PageableResponse<Channel>, blogs: PageableResponse<Channel>, articles: PageableResponse<Article>}` (live "аниме": channels 10/200, blogs 10/83, articles 25/10000, tags empty) |
| `POST search/favorites/{page}?token=` | SearchRequest | `PageableResponse<Release>` (auth; empty body anonymous) |
| `POST search/history/{page}?token=` | SearchRequest | `PageableResponse<Release>` (auth; empty body anonymous) |
| `POST search/profile/list/{status}/{page}?token=` | SearchRequest | `PageableResponse<Release>` (status 0..5 profile list) |

### 4.5 Local search history
- Stored locally (Room table `Search`: `id` autoincrement PK, `type` TEXT, `query` TEXT, `tsLastRequest` INTEGER). `type` constants: `"TYPE_RELEASE"`, `"TYPE_COLLECTION"`, `"TYPE_PROFILE"`, `"TYPE_CHANNELS"`.
- Inserted on **keyboard Enter/search action** (IMEs action 66) if trimmed text non-empty: `query = trimmed`, `type = current search type`, `tsLastRequest = System.currentTimeMillis()/1000`. Typing alone (debounced 500 ms) does not save.
- When query is blank the list shows history: SQL `SELECT * FROM Search WHERE id IN (SELECT MAX(id) FROM Search WHERE type = ? AND TRIM(query) != '' GROUP BY TRIM(query)) ORDER BY tsLastRequest DESC, id DESC LIMIT ?*?, ?` with `(type, page, 25, 25)`. (Newest request per distinct trimmed query first.)
- Removing one history row: `DELETE FROM Search WHERE type = ? AND TRIM(query) = ?`; clearing all: `DELETE FROM Search WHERE type = ?` (list re-queries page 0).
- Search request behaviour: query state starts `""`; text changes → 500 ms debounce → if changed, page=0 reload; requests are cancelled/ignored when text changes (check `state.query` still equals current before applying to avoid mixing).

---

## 5. Schedule

- `GET schedule?token=` (works anonymously; **no params**) → `ScheduleResponse extends Response`:
  `{ "code":0, "monday":[Release], "tuesday":[...], "wednesday":[...], "thursday":[...], "friday":[...], "saturday":[...], "sunday":[...] }`
  Live: monday 2, tuesday 3, wednesday 3, thursday 0, friday 1, saturday 9, sunday 12. Item is full `Release`, but schedule entries have `status: null`, `status_id: 0`, `release_date: ""`; use `title_ru`, `image`, `episodes_released`, `episodes_total`, `id`.
- Screen (`ScheduleFragment` + `ScheduleUiController`): no tabs; one vertical list starting from **today**: `mondayIndex = (Calendar.DAY_OF_WEEK + 5) % 7` (Mon=0…Sun=6); loop i=0..6, day = `(todayIndex + i) % 7`; if that day's list is empty skip; otherwise render a day header (day number = index+1, highlight "today"; localized «каждый понедельник» etc. from `schedule_monday..sunday`) + horizontal carousel (`item_schedule`: poster, title, `episodes_released`/`episodes_total`) + separator. A dismissible hint card (`item_schedule_hint`) is shown while a persisted prefs boolean (default true) is not dismissed; tapping marks it seen. Card click opens `ReleaseFragment(id)`.

---

## 6. Feed («Лента»)

`FeedFragment` = 3 tabs: **0 «Моя лента»** (`MyFeedTabFragment`, requires auth — `NeedAuthFragment` otherwise), **1 «Свежее»** (`LatestFeedTabFragment`), **2 «Управляемые»** (`OwnChannelsFragment`, shown only when logged in).

### 6.1 Endpoints (`FeedApi`)
- `GET feed/all/{page}?channel_id={Long?}&date={Int}&token=` → `PageableResponse<Article>`. Auth required (`{"code":401}` anonymous). Bodyless GET.
  - `channel_id`: optional Long; present only when a channel filter is selected (from "Моя лента" channel sheet; selected channel sent as id; selecting the same channel again clears filter and resets page 0). Retrofit omits null; app passes `null` for all channels.
  - `date`: Int, `FeedTabState.IlI1I111I1`, default `0`; from `res/menu/feed_dates.xml` / `FeedFilterDateModel`: **0 = none** («Последнее», default, no time limit), **1 = day** («24 часа»), **2 = week** («Неделя»), **3 = month** («Месяц»), **4 = year** («Год»), **5 = whole time** («Всё время»).
  - Changing channel/date resets page to 0 and reloads. Page++ on end scroll; stop when page returns < 25.
- `GET feed/latest/all/{page}?token=` → `PageableResponse<Article>` — "Свежее" tab (all channels, new articles, no channel/date params). Auth required.
- `GET feed/latest?token=` → `LatestArticleResponse` = `{code, articleId: Long?}` (Kotlin property `articleId`, no `@JsonProperty` → camelCase key expected; auth required so not verified live — if decoding yields null, accept `article_id` as fallback). Unused in current UI code (legacy).
- Related: channel screen articles `POST channel/{c_id}/article/all/{page}?token=`; channel blog `GET channel/blog/{p_id}?token=` → `{code, channel: Channel, suggestion_count}` (used to get own blog channel).

### 6.2 Article object (feed item)
`{ id, channel: Channel, author: ProfileSlim|null, payload: ArticlePayload, vote: Int, repost_article: Article|null, comment_count, repost_count, vote_count, creation_date (epoch s), last_update_date, is_signed, is_pinned, is_muted, is_deleted, contains_repost_article, has_delete_enforcement, popular_comment: {id, message, vote_count, timestamp, profile:{id, login, avatar}}|null }`
- `ArticlePayload`: `{ "time": Long (ms), "blocks": [Block], "version": "2.26.5", "block_count": Int }`.
- Blocks seen live: `{"id":"…","name":"paragraph","type":"paragraph","data":{"text","text_length"}}`; `header` (`text, level, text_length`); `quote` (`text, caption, alignment, text_length, caption_length`); `delimiter` (`data:{}`); `media` (`items, item_count`); `embed` (`url, hash, embed, image, title, width, height, service, site_name, description`). Render text blocks as markdown/annotated text; media = image grid; embed = link/video card.
- `Channel`: `{id, title, description, cover, avatar, permission, article_count, subscriber_count, creation_date, last_update_date, is_blog, is_commenting_enabled, is_article_suggestion_enabled, is_episode_channel_widget_enabled, episode_channel_widget_sort, episode_channel_widget_popularity_period, episode_channel_widget_article_count, is_linked_to_type, recent_article_count, is_verified, is_deleted, blog_profile_id, channel_badge_id, channel_badge_name, channel_badge_type, channel_badge_url, is_subscribed, is_muted, is_blocked, block_reason, block_expire_date, is_perm_blocked, is_creator, is_administrator_or_higher}`.
- `ArticleCompact` (notifications): `{id, channel: ChannelCompact, payload: ArticlePayload, creation_date, last_update_date}`.
- Article events `POST article/event?token=` body `{"type":"VIEW"|"OPEN"|"READ","entry_point":"UNKNOWN"|"ARTICLE"|"CHANNEL"|"FEED"|"LATEST"|"SEARCH","articles":[Long]}`.

---

## 7. Notifications (auth required; all endpoints return `{"code":401}` anonymously)

All list endpoints: `GET <path>/{page}?token=` → `PageableResponse<ProfileNotification…>` (25/page).

| endpoint | response element |
|---|---|
| `notification/all/{page}` | `PageableResponse<ProfileNotification>` (mixed, polymorphic by `type`) |
| `notification/articles/{page}` | `PageableResponse<ProfileArticleNotification>` |
| `notification/article/comments/{page}` | `PageableResponse<ProfileArticleCommentNotification>` |
| `notification/collectionComments/{page}` | `PageableResponse<ProfileCollectionCommentNotification>` |
| `notification/episodes/{page}` | `PageableResponse<ProfileEpisodeNotification>` |
| `notification/friends/{page}` | `PageableResponse<ProfileFriendNotification>` |
| `notification/related/release/{page}` | `PageableResponse<ProfileRelatedReleaseNotification>` |
| `notification/releaseComments/{page}` | `PageableResponse<ProfileReleaseCommentNotification>` |
| `notification/count` | `{code, count: Long}` — single unread counter (`NotificationCountResponse`), polled by MainPresenter |
| `notification/read` | `Response` — mark all as read (called when notifications screen opened) |
| `notification/delete/all` | `Response` — clear all |

Per-item delete (all GET, path id = notification id, returns `Response`):
`notification/episode/delete/{id}`, `notification/friend/delete/{id}`, `notification/my/article/comment/delete/{id}`, `notification/my/collection/comment/delete/{id}`, `notification/related/release/delete/{id}`, `notification/article/delete/{id}`, `notification/articleComment/delete/{id}`, `notification/releaseComment/delete/{id}`, `notification/collectionComment/delete/{id}`.

### 7.1 ProfileNotification model (`@JsonTypeInfo(property="type")`)
Base fields: `type: String`, `id: Long`, `timestamp: Long` (epoch s), `is_new: Bool`, `is_pushed: Bool`.
| `type` | class | extra keys |
|---|---|---|
| `"friend"` | ProfileFriendNotification | `value: Int`, `by_profile: ProfileSlim` (`{id, login, avatar}`), `status: {id?, name?}` (friend request state) |
| `"episode"` | ProfileEpisodeNotification | `episode: EpisodeCompact` = `{name, release: ReleaseCompact, source: SourceCompact}` |
| `"releaseComment"` | ProfileReleaseCommentNotification | `comment: ReleaseCommentCompact`, `parentComment: ReleaseCommentCompact` |
| `"collectionComment"` | ProfileCollectionCommentNotification | `comment: CollectionCommentCompact` (`{id, message, profile: ProfileSlim, is_spoiler, collection: CollectionCompact}`), `parentComment` |
| `"myCollection"` | ProfileMyCollectionCommentNotification | `collection_comment: CollectionCommentCompact` |
| `"article"` | ProfileArticleNotification | `article: ArticleCompact` |
| `"articleComment"` | ProfileArticleCommentNotification | `comment: ArticleCommentCompact` (`… + article: ArticleCompact`), `parentComment` |
| `"myArticle"` | ProfileMyArticleCommentNotification | `article_comment: ArticleCommentCompact` |
| `"relatedRelease"` | ProfileRelatedReleaseNotification | `release: ReleaseCompact` (`{id, title_ru, image}`) |
| other/unknown | UnsupportedProfileNotification | only base fields |

- `CommentCompact` base: `{id, message, profile: ProfileSlim, is_spoiler}`. `EpisodeCompact`: `{name, release: ReleaseCompact, source: SourceCompact}` (`SourceCompact` has `id`, `name`, `type`…).
- Screen (`NotificationsFragment`): top card `ExtraNotificationsModel` (push-disabled hint or notification prefs), then list of `NotificationStack`s, then loading/empty. Filter menu (`notifications_filter.xml`): filter index in state (default `1`): `1` = all notifications (`all`), `2` = only episodes (`episodes`), `3` = only related releases (`related/release`), `4` = only articles (`articles`), `5` = only friends (`friends`), `6` = only comments (combine `releaseComments` + `collectionComments` + `articleComments`). Actions menu (`notifications_actions.xml`): «Настройки уведомлений» (opens prefs) and «Очистить уведомления» (`notification/delete/all`).
- Server loading algorithm (`NotificationsPresenter`): always fetch `profile/preference/notification/my` + `notification/all/{page}`; fetch the filtered list in parallel (or all 8 lists for filter "all": all, friends, episodes, releaseComments, collectionComments, relatedReleases, articles, articleComments) and merge, then sort **descending by timestamp**.
- Stacking: consecutive notifications (after sorting) with same stack key, same `is_new`, and same calendar day are grouped; stack key: article → `article.channel.id`; episode → `episode.release.id + ":" + episode.source.type.name`; comment notifications → `parentComment.id`; others ungrouped. Collapsed stack shows the last item + "Ещё N …" toggle row (uses `plurals.notifications_stack_more`); expanding shows all; deleting a collapsed stack deletes all ids in it.
- Read/delete: opening screen calls `notification/read`; swipe/delete calls the per-type delete endpoint (and local state removes items, unread counter reduces); `count` gives unread badge on the home header bell.
- Notification settings endpoint: `GET profile/preference/notification/my?token=` → `{is_article_notifications_enabled, is_comment_notifications_enabled, is_episode_notifications_enabled, is_first_episode_notification_enabled, is_my_article_comment_notifications_enabled, is_my_collection_comment_notifications_enabled, is_related_release_notifications_enabled, is_release_type_notifications_enabled, is_report_process_notifications_enabled, profileStatusNotificationPreferences:Set, profileTypeNotificationPreferences:Set, …}`. Toggles are `GET profile/preference/notification/<name>/edit?token=` (article, comment, episode, episode/first, my/article/comment, my/collection/comment, related/release, report/process, selected/releases).

---

## 8. Genres / Types / Related / Streaming / ReleaseVideo / Article screens

### 8.1 Genres (local only)
No genres endpoint. Genre list = `R.array.genres` (see §10.1) used by filter, choose-genres bottom sheet (`ChooseGenresBottomFragment`: multi-select checkboxes, `"@…"` entries are headers, max-unlimited; optional "exclude mode" toggle for matching mode 0/1/2), and release detail genre links (searchBy=5). Release `genres` is a single comma-separated string; split by `", "` for chips.

### 8.2 Types (voice-over studios)
- `GET type/all?token=` → `TypeResponse` = `{code, types:[Type], popular_type_ids:[Long]}` (live: 405 types, 15 popular ids e.g. `[2,365,9,1,151,…]`). `Type`: `{id, name, icon, workers, is_sub, channel_id (Long?|null), episodes_count, view_count, pinned, quality}`. Used in filter (`types` list) and episode type selector.
- `GET type/{typeId}/channel?token=` → `{code, channel: Channel|null, articles:[Article], is_hidden_by_user, are_widgets_hidden_globally, is_widget_eligible}` (live type 1: channel null, articles []).
- `GET type/pin/{releaseId}/{typeId}?token=` / `GET type/unpin/{releaseId}/{typeId}?token=` → `Response` (pin/unpin voice type to release widget).
- `GET type/widget/hide/{typeId}?permanent={bool}&token=` / `GET type/widget/unhide/{typeId}?token=` → `Response`.
- Episode types per release: `GET episode/{releaseId}?token=` → `{code, types:[Type]}` with per-release counts (`episodes_count`, `view_count`, `pinned`, `quality`), then sources `GET episode/{releaseId}/{typeId}` → `SourcesResponse`, episodes `GET episode/{releaseId}/{typeId}/{sourceId}?sort=&token=`.

### 8.3 Related / franchise
`GET related/{relatedId}/{page}?token=` with header `API-Version: v2` (header omitted still works live) → `PageableResponse<Release>` (live related 546 → 19 releases: `content` full `Release`s, `total_count` 19, `total_page_count` 0, `current_page` 0). Screen `RelatedFragment` args: `ID_VALUE` (related id), `NAME_RU_VALUE`, `DESCRIPTION_VALUE`, `IMAGE_VALUE`, `COVER_ANIMATION_VALUE`; header shows the franchise image/name/description + release count; below is paginated grid/list of releases (25/page, reload while 25). `Related` object lives on `Release.related` (null unless extended details) and on `ReleaseSearchResponse.related`: `{id, name, description, image, images:[String], name_ru, release_count, cover_animation}`. Opening a release in the same franchise triggers a reload/EVENT; opening a different franchise pushes a new RelatedFragment. Related releases may also be paginated via `release/{id}?extended_mode=true` (`related_releases`, `recommended_releases` lists).

### 8.4 Streaming platforms
`GET release/streaming/platform/{releaseId}` (**no token param**) → `PageableResponse<ReleaseStreamingPlatform>`; item `{id, name, icon, url, position}` (live release 1256: Кинопоиск etc., 3 items). Screen `ReleaseStreamingPlatformFragment(releaseId, release)` shows header using the passed `Release` and the list sorted by `position`; click opens `url`.

### 8.5 Release videos
- `GET /video/release/{releaseId}` (**no token**) → `ReleaseVideosResponse`: `{code, release: Release, blocks:[{category:{id,name}, videos:[ReleaseVideo]}], streaming_platforms:[ReleaseStreamingPlatform], last_videos:[ReleaseVideo], can_appeal: Bool}` (live 1256: 4 blocks, 14 last_videos).
- `GET /video/release/{releaseId}/{page}` → `PageableResponse<ReleaseVideo>` (all videos of release; 25/page… live 14).
- `GET /video/release/{releaseId}/category/{categoryId}/{page}` → `PageableResponse<ReleaseVideo>`.
- `GET /video/release/categories` → `{code, categories:[{id, name}]}` (live 8: e.g. Трейлеры…).
- `GET /video/profile/{p_id}/{page}?token=` → `PageableResponse<ReleaseVideo>` (profile videos); favorites `GET /releaseVideoFavorite/all/{p_id}/{page}?token=`, add `GET releaseVideoFavorite/add/{r_id}?token=`, delete `GET releaseVideoFavorite/delete/{r_id}?token=` → `FavoritesResponse`.
- `ReleaseVideo` keys (live): `id, release (Release or id), profile (Profile), category:{id,name}, hosting:{id,name,icon}, title, image, url, timestamp, player_url, is_favorite, favorites_count` (field `favorites_count`; `@id` ignored). `ReleaseVideoAppealApi`: `POST /video/appeal/add?token=` body `ReleaseVideoAppealRequest`, `GET /video/appeal/profile/{page}?token=`, `GET /video/appeal/profile/last?token=`, `POST /video/appeal/delete/{appealId}?token=` → `ReleaseVideoAppealResponse`.

### 8.6 Article screen
- `GET article/{a_id}?token=` → `{code, article: Article|null}` (`code 2` = article deleted/not found, `ArticleResponse.ARTICLE_DELETED = 2`; live `article/1` → `{"code":2,"article":null}`).
- Comments: `GET article/comment/all/{a_id}/{page}?sort={int}&token=` → `PageableResponse<ArticleComment>`; `GET article/comment/all/{a_id}/popular?token=` → `PageableResponse<ArticleComment>`; add/reply `POST article/comment/add/{articleId}?token=` body `CommentAddRequest`; votes; `POST article/event?token=` with `{"type":"READ","entry_point":"ARTICLE","articles":[articleId]}` after reading.
- `ArticleFragment` renders `payload.blocks` (see §6.2), header with channel (`channel.title/avatar`, click → channel/blog profile via `channel.blog_profile_id`), author, date, vote/repost/comment counters, tags (tags in blocks/text), related article (`repost_article`), reposts link (`GET article/reposts/{a_id}/{page}?sort=&token=`), votes list (`POST article/votes/{a_id}/{page}?sort=&token=`), `GET article/mute/{a_id}` / `unmute/{a_id}`.
- Channel screen: `GET channel/{c_id}?token=` → `ChannelResponse`; `POST channel/{c_id}/article/all/{page}?token=` → `PageableResponse<Article>`; search inside channel `POST search/channel/{c_id}/...` / `search/articles/{page}` with `{channel_id, query}`.

---

## 9. Release JSON (decoded as `Release` everywhere: filter, discover, schedule, search, collections, related, history, etc.)

Live keys (anonymous, release 1256 + filter items); `@id` is ignored:
`id, poster (hash string), image (full URL), title_ru, title_original, title_alt, year (String "2013"), season (Int 1..4), genres (String "драма, сёнен, …"), country ("Япония"), director, author, translators, studio, source (String|null, lowercase e.g. "манга"), description, note, related (Related|null), category ({id,name}), status ({id,name}|null in schedule), duration (Int minutes), broadcast (Int), episodes_released (Int?), episodes_total (Int?), release_date (String "с 02.10.2011" | ""), rating (Int, e.g. 463844), grade (Double 0..5, e.g. 4.908), vote_1_count..vote_5_count, vote_count, creation_date (epoch s), last_update_date (epoch s), aired_on_date (epoch ms, 0), favorites_count, watching_count, plan_count, completed_count, hold_on_count, dropped_count, is_adult, is_play_disabled, is_tpp_disabled, can_video_appeal, can_torlook_search, is_deleted, age_rating (Int 1..5), your_vote (Int?; camel `my_vote` also mapped), related_count, comment_count, comments_count, collection_count, badge_count, badges_preview, profile_list_status (Int?), status_id (long; server returned 0 anonymously even when status.id=2 → use `status.id`), last_view_timestamp, last_view_episode, last_view_episode_name, last_view_episode_type_name, is_viewed, is_favorite, is_view_blocked, screenshot_images ([hash String]), screenshot_animations ([String]), related_releases ([Release]), recommended_releases ([Release]), episode_last_update, comment_per_day_count, video_banners, profile_release_type_notification_preference_count, is_release_type_notifications_enabled, comments ([]).`
Note: `status` is null in `schedule` entries and in `related` list items `related` is null and `screenshots` `[]`; `release/{id}` adds `screenshots` details, `poster_animation`, etc.
- Release details (as used by screen): country/season/episodes/schedule(from `broadcast`, `release_date`, `status`)/genres/studio/director/author/source; `release_date` may be `""`.
- `GET release/{r_id}?extended_mode=true&token=` → `{code, release: Release}`; `GET release/{r_id}?details=false&extended_mode=…` (skips details); `release/random?extended_mode=true&token=`, `release/random/favorite`, `release/random/profile/list/{p_id}/{status}`, `release/collection/{id}/random` → `ReleaseResponse` (`{code, release}`); vote `GET release/vote/add/{r_id}/{vote}?token=` / `release/vote/delete/{r_id}?token=`.

---

## 10. Appendix

### 10.1 Genres array (`res/values/arrays.xml` → `R.array.genres`, exact order; `@…` = non-selectable section header)
```
авангард, гурман, драма, комедия, повседневность, приключения, романтика, сверхъестественное, спорт, тайна, триллер, ужасы, фантастика, фэнтези, экшен, эротика, этти,
@Аудитория, детское, дзёсей, сэйнэн, сёдзё, сёдзё-ай, сёнен, сёнен-ай,
@Тематика, CGDCT, антропоморфизм, боевые искусства, вампиры, взрослые персонажи, видеоигры, военное, выживание, гарем, гонки, городское фэнтези, гэг-юмор, детектив, жестокость, забота о детях, злодейка, игра с высокими ставками, идолы (жен.), идолы (муж.), изобразительное искусство, исполнительское искусство, исторический, исэкай, иясикэй, командный спорт, космос, кроссдрессинг, культура отаку, любовный многоугольник, магическая смена пола, махо-сёдзё, медицина, меха, мифология, музыка, образовательное, организованная преступность, пародия, питомцы, психологическое, путешествие во времени, работа, реверс-гарем, реинкарнация, романтический подтекст, самураи, спортивные единоборства, стратегические игры, супер сила, удостоено наград, хулиганы, школа, шоу-бизнес
```
(79 items = 77 selectable genres + 2 headers. Release `genres` string uses the same lowercase names, e.g. `"фантастика, фэнтези, экшен, городское фэнтези, супер сила"`.)

### 10.2 Other local arrays
- `studios`: `"Неважно"` + 172 names (A-1 Pictures … 8bit) — full list in `arrays.xml`.
- URLs: images are full URLs in `image`/`avatar`/`cover`; `poster` is a hash; build poster URL as `https://s.anixmirai.com/posters/{poster}.jpg` (observed in API responses), avatars in JSON are already absolute.

### 10.3 Endpoint quick reference
| Feature | Method & path | Auth | Params / body | Response |
|---|---|---|---|---|
| Home/custom/filtered/top | POST `filter/{page}` | no | `?extended_mode=true&token=` body `FilterRequest` | `PageableResponse<Release>` |
| Discover hub | GET `discover/hub` | no (recommendations need auth) | `?recommendations_previous_page=&collections_previous_page=&token=` | `DiscoverHubResponse` |
| Discover recommendations | POST `discover/recommendations/{page}` | yes | `?previous_page=&token=` no body | `PageableResponse<Release>` |
| Discover watching | POST `discover/watching/{page}` | no | `?token=` no body | `PageableResponse<Release>` |
| Collections hub | GET `collection/hub` | partial | `?token=` | `CollectionHubResponse` |
| Collections list | GET `collection/all/{page}` | no | `?previous_page=&where=1&sort=&token=` | `PageableResponse<Collection>` |
| Release search | POST `search/releases/{page}` | no | `?token=` header `API-Version: v2`, body `SearchRequest` | `ReleaseSearchResponse` |
| Other search | POST `search/.../{page}` | mixed | see §4.4 | `PageableResponse<…>` / `FeedSearchResponse` |
| Schedule | GET `schedule` | no | — | `ScheduleResponse` |
| Feed all | GET `feed/all/{page}` | yes | `?channel_id=&date=&token=` | `PageableResponse<Article>` |
| Feed latest list | GET `feed/latest/all/{page}` | yes | `?token=` | `PageableResponse<Article>` |
| Feed latest id | GET `feed/latest` | yes | `?token=` | `LatestArticleResponse {code, articleId}` |
| Notifications | GET `notification/...` | yes | see §7 | Pageable / `{code,count}` / Response |
| Related | GET `related/{id}/{page}` | no | `?token=` header `API-Version: v2` | `PageableResponse<Release>` |
| Streaming platforms | GET `release/streaming/platform/{releaseId}` | no | — | `PageableResponse<ReleaseStreamingPlatform>` |
| Release videos main | GET `/video/release/{releaseId}` | no | — | `ReleaseVideosResponse` |
| Release videos page | GET `/video/release/{releaseId}/{page}` | no | — | `PageableResponse<ReleaseVideo>` |
| Video category | GET `/video/release/{releaseId}/category/{categoryId}/{page}` | no | — | `PageableResponse<ReleaseVideo>` |
| Video categories | GET `/video/release/categories` | no | — | `ReleaseVideoCategoriesResponse` |
| Types | GET `type/all` | no | `?token=` | `TypeResponse` |
| Type channel | GET `type/{typeId}/channel` | no | `?token=` | `TypeChannelResponse` |
| Article | GET `article/{a_id}` | no | `?token=` | `ArticleResponse {code, article}` |
| Config bulletins | GET `config/bulletins` | no | `?version_code=26122510&is_beta=false&token=` | `{code, bulletins, refresh_seconds}` |

### 10.4 Gotchas
1. HTTP is always 200; check `code` (401 = not logged in, 2 = not found/deleted for article/release videos, 1 = generic failure).
2. `filter`, `related`, `discover/watching`: ignore `total_count`/`total_page_count`; paginate by `content.count >= 25`.
3. `collection/all` and collections hub `weekly` are the exception: real totals + `previous_page` required for shuffle/random sorts.
4. `search/releases` response shape depends on `API-Version: v2`; always send it, and handle `related == null`.
5. `SearchRequest.searchBy` is camelCase; filter request keys are a mix: `country`, `sort`, `season`, `studio`, `source`, `genres`, `types` are bare; most others snake_case (`category_id`, `status_id`, `start_year`, `end_year`, `episodes_from`, `episodes_to`, `episode_duration_from`, `episode_duration_to`, `genres_mode`, `is_genres_exclude_mode_enabled`, `profile_list_exclusions`, `age_ratings`).
6. `country` filter values are localized Russian names (`"Япония"`, `"Китай"`, `"Южная Корея"`), not ids.
7. `schedule`: weekdays are lowercase keys `monday..sunday`; `status` null; start list from today.
8. `age_rating` in Release = 1..5; filter `age_ratings` uses 1..5 (same encoding), not 0-based.
9. Discover hub lists are shuffled client-side (`recommendations` always; `collections` if `collections_page_count > 1`).
10. Notifications: `notification/all` is polymorphic on `type`; unknown types must be tolerated (`UnsupportedProfileNotification`); `is_new`/`is_pushed` snake keys; `myArticle`/`myCollection` use `article_comment`/`collection_comment` keys.
11. Article payload `version` "2.26.5"; blocks are a JSON array with `type`/`name`; unknown block types should render a fallback ("unsupported block").
12. Empty-token calls to `search/favorites`, `search/history`, `search/favoriteCollections` return an empty body instead of `{"code":401}` — treat empty body as auth-required/failure.

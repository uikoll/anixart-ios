# AnixArt (com.swiftsoft.anixartd) — Release / Episodes / Player / Comments / Collections / Articles / Videos

Source of truth: decompiled 11.2 sources in `anixart-jadx\sources\com\swiftsoft\anixartd`, string map `anix_strmap.json`, live API checks on `https://api-s.anixsekai.com/` (2026-12-25, public endpoints, empty token).
All paths are relative to base URL. Most endpoints carry `?token=<token>` (guest → empty string, still sent as `token=`); endpoints marked "—" in the tables take no token. All request bodies are JSON (Jackson) unless noted. Requests use the app UA `AnixArtApp/11.2-<ver> (Android 16; SDK 36; arm64-v8a; samsung SM-S918B; ru)` (public endpoints accept an empty token with that UA).

---

## 0. Global conventions & gotchas

### Envelope
- `Response`: `{ "code": int }`. `0` = success, `1` = generic failure, `401` = invalid token, `402` = banned, `403` = perm banned. Feature endpoints add their own codes (listed below).
- `PageableResponse<T>`: `{ "code": int, "content": [T], "current_page": int, "total_count": long, "total_page_count": int }`.
  - **Pages are 0-based** (verified live: comments, `collection/{id}/releases`, `/video/release/{id}/{page}`, related, badges, videos all start at 0; next page = page+1).
  - Page size is 25 for collections/videos; comments return server-defined page (live first page returned 13 of 13). Do not drive "has more" from `total_page_count` (live returns `0` there) — the app checks `content.size() >= 25` / empty content.
- Errors: HTTP-level failures are exceptions; logical failures are HTTP 200 with non-zero `code`.

### Jackson object-identity gotcha (`@id`) — CRITICAL for Swift Codable
Entities annotated `@JsonIdentityInfo(generator = IntSequenceGenerator, property = "@id")`: `Release`, `Episode`, `Type`, `Source`, `Collection`, `ReleaseComment`, `CollectionComment`, `Article`, `ArticleComment`, `ReleaseVideo`, `Channel`, `ChannelProfile`, `ChannelBlock`, `LastWatchedEpisode`, `Interesting`, `ProfileRole`, `CommentWeek`.
- First occurrence in a response: full object **plus** `"@id": <sequence int>` (e.g. `"release": {"@id": 2, "id": 21054, ...}`).
- Later occurrences of the same object in the same response: **just the integer** `@id` (e.g. in `episode/{r}/{t}/{s}`: episode[0].release = object, episodes[1..].release = `2`, episodes[1..].source = `3`; in live video response `"release": 1`).
- Swift decoders must accept `object | Int` for these nested references (or ignore them: episode list only needs `releaseId`/`sourceId`, comment lists only need inline `profile` + minimal `release`).
- Fields NOT identity-annotated (always full objects in samples): `ProfileCompact`, `ProfileSlim`, `Category`, `ReleaseStatus`, `Related`, `Badge`, `ReleaseVideoCategory`, `ReleaseVideoHosting`, `ReleaseVideoBanner`, `ReleaseStreamingPlatform`, `EpisodeUpdate`, `EpisodeSegment`.

### Other
- Timestamps: unix seconds (long/int).
- Nullable ints sent as `null`: `your_vote`, `profile_list_status`, `episodes_total`, `episodes_released`, `last_view_episode`.
- Images are full URLs; posters sometimes appear as bare S3 key in `poster` — always use `image`/`image_url` fields for display.
- Release `genres` is a single comma-separated string (`"Приключения, Сёнен, ..."`), not an array.

---

## 1. Release screen

### 1.1 Detail endpoint
| Method | Path | Query | Response |
|---|---|---|---|
| GET | `release/{r_id}` | `extended_mode=true`, `token` | `ReleaseResponse { code, release }` |
| GET | `release/{r_id}?details=false` | `extended_mode=true`, `token` | same; `comments`, `related_releases`, `recommended_releases`, `video_banners`, `badges_preview`, `screenshot_images`, `screenshot_animations` are empty/omitted (verified live). App's `releaseWithoutDetails()`. |
| GET | `release/random` | `extended_mode=true`, `token` | `ReleaseResponse` |
| GET | `release/collection/{id}/random` | `extended_mode=true`, `token` | `ReleaseResponse` |
| GET | `release/random/favorite` | `extended_mode=true`, `token` | `ReleaseResponse` |
| GET | `release/random/profile/list/{p_id}/{status}` | `extended_mode=true`, `token` | `ReleaseResponse` |

- App always loads detail with `extended_mode=true` and full details. `extended_mode` true/false returned identical release JSON in live test; keep sending `true`.
- `code != 0` or `release == null` → "release unavailable" screen (still shows profile-list / favorite buttons if release object was cached).

### 1.2 `Release` JSON (real field names; UI-relevant ones)
```jsonc
{
  "@id": 1, "id": 21054,
  "poster": "key-or-url", "image": "https://s3.anixmirai.com/posters/....jpg",
  "title_ru": "...", "title_original": "...", "title_alt": "alt1\nalt2",
  "year": "2026",                      // string!
  "release_date": "",                  // free-form string, often ""
  "aired_on_date": 1797454800,         // unix seconds (0 allowed)
  "creation_date": 1797641699, "last_update_date": 1798095784,
  "status": { "id": 2, "name": "Онгоинг" },        // 1=Вышел, 2=Онгоинг, 3=Анонс
  "category": { "id": 1, "name": "Сериал" },       // 1=Сериал, 2=Фильм
  "genres": "Приключения, Сёнен, Боевые искусства", // comma-separated string
  "country": "Китай", "director": "...", "author": "...", "translators": "",
  "studio": "BUILD DREAM", "source": "Китай-оригинал",  // "source" = первоисточник
  "description": "....\n\n....", "note": null,
  "note_background_color_light": null, "note_text_color_light": null,
  "note_background_color_dark": null,  "note_text_color_dark": null,
  "restriction_note": null,
  "duration": 29,                      // minutes
  "season": 1, "broadcast": 0,         // broadcast: weekday index (0 = none)
  "episodes_released": 5, "episodes_total": 26,    // nullable ints
  "age_rating": 4,                     // 1→"0+", 2→"6+", 3→"12+", 4→"16+", 5→"18+", 0/null→none
  "rating": 191,                       // weighted position/score (int)
  "grade": 4.775,                      // stars 0..5 (double; display with "%.1f" only if vote_count > 50 && status.id != 3)
  "vote_count": 40,
  "vote_1_count": 2, "vote_2_count": 0, "vote_3_count": 0, "vote_4_count": 1, "vote_5_count": 37,
  "your_vote": 0,                      // 0/null or 1..5 (user's vote)
  "watching_count": 234, "plan_count": 315, "completed_count": 10, "hold_on_count": 63, "dropped_count": 38,
  "favorites_count": 387,
  "is_adult": false, "is_play_disabled": false, "is_view_blocked": false, "is_deleted": false,
  "is_tpp_disabled": false,            // third-party/official-platforms-only
  "can_video_appeal": false, "can_torlook_search": true,
  "is_favorite": false,
  "profile_list_status": 0,            // 0 none, 1 watching, 2 plan, 3 completed, 4 hold on, 5 dropped
  "is_viewed": false, "last_view_timestamp": 0, "last_view_episode": null,
  "last_view_episode_name": null, "last_view_episode_type_name": null,
  "comment_count": 0, "comments_count": 0,  // both present; app uses comment_count
  "comment_per_day_count": 0, "collection_count": 0, "badge_count": 0, "related_count": 0,
  "badges_preview": [ /* Badge */ ],
  "screenshot_images": ["url1", "..."],
  "screenshot_animations": ["url1", "..."],   // parallel to screenshot_images (missing trailing = nil)
  "video_banners": [ /* ReleaseVideoBanner */ ],
  "comments": [ /* ReleaseComment preview, server returns up to 5 */ ],
  "related_releases": [ /* Release preview (franchise) */ ],
  "recommended_releases": [ /* Release, live returns 25 */ ],
  "related": { "id": 1, "name": "null", "description": null, "image": "", "images": null, "name_ru": "null", "release_count": 0, "cover_animation": null },
  "episode_last_update": { "last_episode_update_date": 1798154406, "last_episode_update_name": "5 серия",
                           "last_episode_source_update_id": 438, "last_episode_source_update_name": "Kodik",
                           "last_episode_type_update_id": 387, "lastEpisodeTypeUpdateName": "MDA" },  // note camelCase key!
  "profile_release_type_notification_preference_count": 0,
  "is_release_type_notifications_enabled": false
}
```
- Announcement release = `status.id == 3` (ratings card title switches to "Списки"/lists; grade hidden).
- `is_play_disabled` / `is_view_blocked` / `is_tpp_disabled` / `status.id == 3` gate playback (see `ReleaseWatchAccess` in §3.6).
- 18+ gate: if `age_rating == 5` ("18+") and pref `IS_ADULT == false` → adult-warning overlay (`IncludeAdultWaringBinding`) is shown over the page after load with "confirm 18+" (sets `IS_ADULT=true`) and "back" actions. `is_deleted == true` → release unavailable screen.

### 1.3 Page structure (Epoxy model order in `ReleaseUiController.buildModels`)
The release page is one vertical list. Data sources in brackets.

1. **Hero** — poster (+ animated poster `poster_animation`), titles, `year`, `category` + `status` line, `age_rating`, badge preview, rating, description snippet, note pill (`note` + 4 color fields; tap shows full note), and action strip: **Watch / Continue** (uses `last_view_episode`/`last_view_episode_name`/`last_view_episode_type_name` or locally stored `LastWatchedEpisode` if pref `IS_REMEMBERING_TYPE_SOURCE`), **profile-list status button** (`profile_list_status`, opens `ListStatusPicker` 0..5), **favorite heart** (`is_favorite`), **notifications bell** (`profile_release_type_notification_preference_count` + `is_release_type_notifications_enabled`), **collections**. Tapping Watch when playable opens the Episodes screen (it also preloads `episode/{releaseId}`, `prefs types`, `type/channel` if remembered type/source).
2. **Notice** — only if `note` non-empty (same data, full-width card).
3. **About** (phone layout only) — `description` + genre chips from `genres` (tap genre → search).
4. **Loading placeholder** while `release == null` / loading.
5. **Screenshots** — header (count) + horizontal carousel from `screenshot_images` / `screenshot_animations`; tap opens full-screen image viewer.
6. **Videos** — from `video_banners` (max 4 tiles; "Ещё" → `ReleaseVideosFragment(releaseId)`). Each banner: `{name, image, action_id, value, is_new}`; `action_id == 0` → open `ReleaseVideoCategoryFragment(releaseId, category{id=value, name})`; `action_id == 1` → open `value` URL externally. If banners empty and `can_video_appeal` → header with "Обжаловать" → `ReleaseVideoAppealFragment(releaseId)` + empty text.
7. **Franchise (`related_releases`)** — shown only if `related_count > related_releases.size` and `related != null` (usually 3 items, highlight current release); header action → `RelatedFragment(relatedId=related.id, currentReleaseId)`.
8. **Ratings card + Details card** (side-by-side on tablets):
   - Ratings: `your_vote` (stars; tapping star → rating dialog, §1.4), `grade`, `vote_count`, `vote_1_count..vote_5_count` histogram, and list counts `watching_count`, `plan_count`, `completed_count`, `hold_on_count`, `dropped_count`.
   - Details: `country`, `season` (valid 1..4), `year`, `episodes_released`/`episodes_total`, `duration`, `category`, `status`, `broadcast` (1..7), `genres`, `studio`, `director`, `author`, `source`.
9. **Links card** — badges (`badge_count`, `badges_preview` first 3 joined, → `ReleaseBadgesFragment(releaseId)`), collections (`collection_count` → `ReleaseCollectionsFragment(release)`), plus deleted flag (`is_deleted`).
10. **Recommended** — horizontal carousel of `recommended_releases` (grade shown iff `status.id != 3 && vote_count > 50`).
11. **Comments preview** — header "Комментарии / Популярные и актуальные"; "Показать ещё" button if `comment_count > 3` (opens full `ReleaseCommentsFragment(releaseId, release)`); items = `comments` (up to 5 from server, each rendered like normal comment: profile, message, spoiler, votes, timestamp, edited/deleted, reply_count, posted_at_episode); if empty → "no comments"; then **comment input row** (spoiler toggle + send; min 5 / max 720 chars; calls `release/comment/add/{releaseId}` with `parentCommentId=null, replyToProfileId=null`; on success re-fetches release detail and shows "comment sent").
12. **Bottom sheet "more"** (`RELEASE_MORE_BOTTOM_TAG`): random (in list/favorite/collection context), notifications, add shortcut, report (`POST report/release` with `{entity_id, message, reason}`), add to collection (`onAddToCollection`).

Section header actions (`ReleaseUiController` constants): `1` video appeal, `2` related list, `3` all comments, `4` all videos.

### 1.4 Release vote
| Method | Path | Params | Response |
|---|---|---|---|
| GET | `release/vote/add/{r_id}/{vote}` | `vote` = 1..5, `token` | `VoteReleaseResponse { code }` |
| GET | `release/vote/delete/{r_id}` | `token` | `DeleteVoteReleaseResponse { code }` |

- `vote` semantics: 1..5 stars (1="Ужасно" … 5="Отлично"). Re-sending the **same** vote value replaces it; to remove a vote you must call `release/vote/delete/{r_id}`.
- Client flow (`RatingConfirmationDialogFragment` from tapping a star in the ratings card):
  1. Tap a star → if guest → auth prompt; else open dialog (`RELEASE_ID_VALUE`, `RATING_VALUE`).
  2. Dialog stage 1 (title = label for star: "Ужасно/Плохо/Нормально/Хорошо/Отлично"; stars 1..5 selectable; buttons `send` / `cancel`): confirm → request code `SUBMIT_RATING_BUTTON` → `release/vote/add/{r_id}/{vote}`.
  3. On success: `your_vote = vote`, then **re-fetch release** (`release/{id}`) and reload page state (dialog switches to stage 2 "Оценка принята").
  4. Dialog stage 2 (optional): comment text 5..720 chars + spoiler checkbox "Содержит спойлер"; `send` → `SUBMIT_COMMENT_BUTTON` → `release/comment/add/{releaseId}` with `CommentAddRequest(null, null, msg, spoiler)`; "Нет, спасибо" → `SKIP_COMMENT_BUTTON` just closes.
- Vote replacement: calling `release/vote/add/{r_id}/{otherVote}` replaces the existing vote (no delete first).
- Delete vote (`release/vote/delete/{r_id}`) is triggered from vote-list screens (profile "Мои оценки"/unvoted lists; app event `ll1II1III(release)`); on `code == 0`: `your_vote = null`, `voted_at = 0`, local `is_viewed`/history untouched, refresh release. The ratings card itself has no delete button.
- Any non-zero code on vote add → dialog `onVoteFailed` ("Не удалось отправить оценку"); delete failure → `onDelVoteFailed`. (Strings `error_vote_banned`, `error_vote_negative_limit_reached` exist for banned/limit cases.)
- Related vote-list endpoints (where "delete vote" lives): `GET /profile/vote/release/unvoted/{page}?token` → `PageableResponse<Release>`; `GET /profile/vote/release/voted/{p_id}/{page}?sort&token` → `PageableResponse<Release>`; `GET /profile/vote/release/unvoted/last?token` → `PageableResponse<Release>`. (Note the leading slash in the Retrofit annotations — harmless relative to base URL.)

---

## 2. Profile list & favorite

### 2.1 Profile list (5 statuses + none)
`profile_list_status`: `0` нет, `1` Смотрю, `2` В планах, `3` Просмотрено, `4` Отложено, `5` Брошено. List count fields: 1→`watching_count`, 2→`plan_count`, 3→`completed_count`, 4→`hold_on_count`, 5→`dropped_count`.

| Method | Path | Params | Response |
|---|---|---|---|
| GET | `profile/list/add/{status}/{r_id}` | `token` | `ProfileListResponse { code }` (code-only) |
| GET | `profile/list/delete/{status}/{r_id}` | `token` | `ProfileListResponse { code }` |
| GET | `profile/list/all/{status}/{page}` | `sort` (Integer, opt), `filter_announce` (Integer, opt), `token` | `PageableResponse<Release>` |
| GET | `profile/list/all/{p_id}/{status}/{page}` | same | `PageableResponse<Release>` |

Client logic (single `ReleaseChange` "optimistic with settle", latest request wins on rapid toggles):
- Choosing new status in picker: if `new == current` → no request. Otherwise:
  - `new == 0` (remove from list) → `profile/list/delete/{oldStatus}/{r_id}` (old status from release).
  - `new != 0` → `profile/list/add/{newStatus}/{r_id}` only (the server moves the release from the old list to the new one; no separate delete call).
- On success (`code == 0`): decrement old status count (floor 0) and increment new status count on the release object (`watching_count` for 1, `plan_count` 2, `completed_count` 3, `hold_on_count` 4, `dropped_count` 5), set `profile_list_status = new`; emit shared update. On failure: toast "Не удалось изменить список" (string `release_list_failed`), keep old status.
- Cross-screen sync is done via event bus in app; in Swift just re-fetch/update shared model.

### 2.2 Favorite (release)
| Method | Path | Params | Response |
|---|---|---|---|
| GET | `favorite/add/{r_id}` | `token` | `FavoritesResponse { code }`: `0` ok, `2` RELEASE_NOT_FOUND, `3` RELEASE_ALREADY_IN_FAVORITE |
| GET | `favorite/delete/{r_id}` | `token` | `FavoritesResponse { code }` |
| GET | `favorite/all/{page}` | `sort` (Integer, opt), `filter_announce` (Integer, opt), `token` | `PageableResponse<Release>` |

Client logic:
- Toggle desired `newFavorite = !is_favorite`. Optimistic UI, then:
  - add: `code == 0` → `is_favorite = true`, `favorites_count += 1`; `code == 3` → `is_favorite = true` but count unchanged (treat as success); other → failure + revert/toast.
  - delete: `code == 0` → `is_favorite = false`, `favorites_count = max(0, count-1)`; else failure.
- Favorite state is also embedded in `Release.is_favorite`; release video favorites use the same response shape (`releaseVideoFavorite/add|delete/{r_id}`).

---

## 3. Episodes

### 3.1 Endpoints
| Method | Path | Params | Response |
|---|---|---|---|
| GET | `episode/{releaseId}` | `token` | `TypesResponse { code, types: [Type] }` |
| GET | `episode/{releaseId}/{typeId}` | — (no token) | `SourcesResponse { code, sources: [Source] }` |
| GET | `episode/{releaseId}/{typeId}/{sourceId}` | `sort` (1 asc default, 2 desc — verified live), `token` | `EpisodeResponse { code, episodes: [Episode] }` |
| GET | `episode/target/{releaseId}/{sourceId}/{position}` | — | `EpisodeTargetResponse { code, episode, download_speed_limit }` |
| GET | `episode/target/{releaseId}/{sourceId}/{position}?download=true` | — | `EpisodeTargetResponse` (download flow; codes `2` DOWNLOAD_RESTRICTED, `3` DOWNLOAD_SOURCE_RESTRICTED) |
| POST | `episode/watch/{releaseId}/{sourceId}/{position}` | `token` | `EpisodeWatchResponse { code }` |
| POST | `episode/watch/{releaseId}/{sourceId}` | `token` | `EpisodeWatchResponse { code }` (whole source) |
| POST | `episode/unwatch/{releaseId}/{sourceId}/{position}` | `token` | `EpisodeUnwatchResponse { code }` |
| POST | `episode/unwatch/{releaseId}/{sourceId}` | `token` | `EpisodeUnwatchResponse { code }` (whole source) |
| GET | `episode/watched` | `release_ids=1,2,3` (comma separated), `token` | `EpisodeWatchedResponse { code, sources: [{release_id, source_id, positions:[int]}] }` |
| GET | `episode/updates/{releaseId}/{page}` | — | `PageableResponse<EpisodeUpdate>` |
| GET | `history/add/{r_id}/{s_id}/{position}` | `token` | `HistoryResponse { code }` (mark "watched history" + `release.last_view_*`) |
| GET | `history/delete/{r_id}` | `token` | `HistoryResponse { code }` |

### 3.2 Entities
```jsonc
// Type
{ "@id": 1, "id": 48, "name": "Animy", "icon": "https://.../animy.jpg", "workers": null,
  "is_sub": false, "channel_id": null, "episodes_count": 5, "view_count": 1212, "pinned": false, "quality": 0 }

// Source
{ "@id": 1, "id": 63, "type": { /* Type */ }, "name": "Kodik", "episodes_count": 5,
  "quality": 0, "is_download_disabled": false, "download_speed_limit": 0 }

// Episode
{ "@id": 1, "releaseId": 21054, "sourceId": 63, "position": 1, "name": "1 серия",
  "release": { /* Release or int @id ref */ }, "source": { /* Source or int @id ref */ },
  "url": "https://kodikplayer.com/seria/1705326/<hash>/720p",
  "iframe": true,                    // true => embed page, false => direct/HLS URL (WebView or native)
  "addedDate": 0, "quality": 0,      // quality: int (0 unknown)
  "segments": { /* Map<String, EpisodeSegment> – usually {} in list; filled in episode/target */ },
  "is_filler": false, "is_watched": false }
// NOTE: playbackPosition / playbackDuration (ms) are client-side DB fields only — not present in server JSON.

// EpisodeSegment (map values in segments)
{ "start": 0, "end": 90, "title": "Опенинг", "is_skippable": true }   // seconds
// Keys observed in app logic: "opening", "ending" (string suffix "_<n>" is stripped, e.g. "opening_1")
```
- `segments` is `Map<String, EpisodeSegment>`: `start`/`end` in **seconds**, `is_skippable`, optional `title`. Player looks for a skippable segment where `start*1000 <= position < min(end*1000, duration-1000)` and shows "Пропустить опенинг/эндинг" (key `opening` → opening, `ending` → ending, else generic; custom `title` overrides label). Shown for max 5 s after segment appears; when player position is within 5 s of episode end the episode is auto-marked watched.

### 3.3 Playback path built by Episodes screen
1. Release page → Watch: `GET episode/{releaseId}` (Types, token) in parallel with `type/channel` and notification-pref types; cached type/source from prefs (`IS_REMEMBERING_TYPE_SOURCE`) auto-selects type → `GET episode/{releaseId}/{typeId}` → sources; auto-selects source → `GET episode/{releaseId}/{typeId}/{sourceId}?sort=1`.
2. Type sorting: pinned first (`pinned` desc) then `is_sub`/name; filter pref `SELECTED_TYPES_SORT`: 0=all, 1=voiceover (`is_sub == false`), 2=subtitles (`is_sub == true`).
3. Episodes sort pref `SORT_EPISODES`: 1 = ascending (default), 2 = descending.
4. On episode tap (`l1Il1l1ll(episode, player)`): also `llIlIIIIl1(position, true)` → local DB mark watched + queue watch (§3.4); if authorized also `GET history/add/{releaseId}/{sourceId}/{position}`.
5. Player selection (`player` ids): `0` = ask each time (dialog every tap), `1` = WebPlayer, `2` = SwiftPlayer (or legacy player if pref `SWIFT_PLAYER_LEGACY`), `3` = third-party (MX/VLC/AnixPlayer), `4` = AnixPlayer playlist. Chosen value stored in `LAST_SELECTED_PLAYER` unless "ask always" checked.
6. If player == 1 (WebPlayer): **no target call** — launch WebPlayer with `episode.url` and `episode.iframe` as-is.
7. If player == 2 or 3: `GET episode/target/{releaseId}/{sourceId}/{position}` → returns a fresh `episode` with **signed `url`** (e.g. Kodik adds `?d=2026122522&s=<sig>&ip=<ip>`) and `segments`; parse `target.episode.url` with the matching Parser (see §4) then launch SwiftPlayer / third-party with parsed quality map. On SwiftPlayer target error → parsing failed.
   - Client should prefer `target.episode.url` (fallback to list episode's url if target.episode null).
   - Store/replace the episode locally with target response (keeps segments & signed url in memory only).
8. `episode/target?download=true` is used only by the download manager (`EpisodeLinkResolver`), returns codes 2/3 when downloads restricted.

### 3.4 Watch / unwatch / bulk watched semantics
- Only for authorized users (`!IS_GUEST && token != ""`). Guest → skip silently.
- On playback start (and when "mark watched" pressed): mark episode locally `is_watched = true, playbackPosition = 0`, enqueue `PendingEpisodeWatch(releaseId, sourceId, position, action=0 WATCH, addHistory=false)` → sends `POST episode/watch/{r}/{s}/{pos}` (with `token`). Retried on failure with backoff 15s / 60s / 300s.
- Mark single episode unwatched: `POST episode/unwatch/{r}/{s}/{pos}`; resets `playbackPosition=0`.
- "Mark all watched / all unwatched" for a source (present in episodes menu): `POST episode/watch/{releaseId}/{sourceId}` or `POST episode/unwatch/{releaseId}/{sourceId}` (no position). Locally sets `is_watched` for every episode of that source.
- "Mark previous watched" (multi-select/watched up to N): for each selected position != current, send watch(pos) and `history/add/{r}/{s}/{pos}`.
- `history/add` is called separately from watch: on playback start and on "mark watched" actions (authorized only) — it updates the server-side "last viewed episode" (`release.last_view_episode`, `last_view_timestamp`, history list).
- `GET episode/watched?release_ids=a,b,c` = **bulk reconciliation for downloaded episodes**: app sends up to 50 comma-separated release ids; response lists `sources[{release_id, source_id, positions}]` = all positions the server considers watched; client diffs against local DB and flips local `is_watched` flags. (Not needed for initial online list — episode list already includes `is_watched`.)

### 3.5 iframe vs direct
- `iframe == true` (Kodik and embed hosts): `url` is an HTML player page; it cannot be fed to AVPlayer. Use WKWebView path (see §4.3), or parse it to direct/HLS links via the host-specific parser.
- `iframe == false`: `url` is a direct media URL or HLS manifest (`.m3u8`) / DASH; native player or WKWebView depending on player choice.
- Download availability (`Episode.isDownloadAvailable`): by URL host — allowed for Kodik, Sibnet, SovetRomantica, Myvi, Allvideo/`secvideo1.online`/`csst.online`/`sstrge.online`, StudioMir, VK; disallowed for Mail.ru, Anilibria/`anilibria.*`, Rutube, OK.ru.

### 3.6 Playability gating (`ReleaseWatchAccess`)
- `status.id == 3` → ANNOUNCEMENT (no episodes yet).
- `is_view_blocked == true` → BLOCKED.
- `is_play_disabled == true` → DISABLED.
- `is_tpp_disabled == true` → OFFICIAL_PLATFORMS_ONLY (episodes hidden; show streaming platforms instead).
- else AVAILABLE.
- Age gate: `age_rating == 5` and `IS_ADULT` pref false → adult-warning overlay over the page (see §1.2).

---

## 4. Player

### 4.1 Selection & launch
- **SwiftPlayer (new, Media3/ExoPlayer)** = default native player; **SwiftPlayerLegacy** = old ExoPlayer path (pref `SWIFT_PLAYER_LEGACY`, default true in 11.2; both accept the same parsed stream map, legacy uses same quality map via `Parser.Il111I11II`).
- **WebPlayer** = WebView-based player for iframe pages or raw `iframe == false` URLs when user picks it.
- **Third-party** = external apps (MX Player, VLC, AnixPlayer). Not relevant for iOS.
- Launch data passed to native player: `quality -> stream URL` map (keys `"Default","360p","480p","720p","1080p","1440p","2160p"`; missing = null), `cookie` and `referer` strings, `playbackPosition` (ms) restored from local `Episode` DB (`playbackPosition`, saved via player seek events), episode list + index + sort for next/prev.
- Parser interface result: two parallel maps per quality key: **`getQuality(name)` = HLS manifest URL (primary, used by player & third-party)**, and **`getDirect(name)` = stripped URL (used by download resolver)**. In code: `Il111I11II(name)` → `lII1l1llI1` map (primary/HLS); `I11ll1IlIl(name)` → `Il111I11II` map (direct). The `EpisodesFragment` path sends primary map only.
- Quality preference (`SELECTED_VIDEO_QUALITY_V2`, default index 1 = "360p"); quality list built in order `Default, 360p, 480p, 720p, 1080p, 1440p, 2160p`; UI adds `" +"` suffix for higher fallback option when max quality is missing; `PlayerQuality.II111111lI` builds it.
- If parser yields no stream for any of Default/360p/480p/720p/1080p → parsing failed dialog.
- Kodik + pref `KODIK_IFRAME_AD == true` + not premium + ad mode pref (`SELECTED_KODIK_VIDEO_QUALITY`) `== 1`: hide 720p/1080p/1440p/2160p (set null) — "no ads => remove high qualities". Same rule in both players.
- Player HTTP headers (native player): `User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/96.0.4664.45 Safari/537.36`, `Referer: <referer or episode URL>`, `Cookie: <cookie if non-empty>`. Cleartext allowed, DoH fallback (Google/Cloudflare) if DNS fails.
- At playback start: (authorized) `history/add`, `episode/watch` (as above), local DB set watched, and save `LastWatchedEpisode`.
- On close/finish: save `playbackPosition` (ms) and `playbackDuration` into local Episode DB; if within 5 s of end → mark watched (`position = -1` sentinel to watch whole episode).

### 4.2 Parser summary (`Parser.Companion.get(url)` dispatches on `Common.getDomain(url)`)
| Host(s) | Parser | What it does / result keys |
|---|---|---|
| `kodik.cc`, `kodik.info`, `aniqit.com`, `kodikplayer.com` | **KodikParser** | URL must have signed `?d=...`. Splits at `d=`: `part0` = URL before `d=` (trailing `?` dropped), `part1` = rest. Calls `https://kodikres.com/api/video-links?p=56a768d08f43091901c44b54fe970049&link=<part0 with https://→//>&d=<part1>` (UA Chrome/86 from Parser). Response is JSON with `"360":{"src":".."}`, `"480"`, `"720"`, `"1080"` (+ possibly `"1440"`? not matched). For each matched quality: `hls = src.replace(":hls:hls.m3u8", ":hls:manifest.m3u8")` stored as primary; `direct = src.replace(":hls:manifest.m3u8","").replace(":hls:hls.m3u8","")` stored as direct. Prefix `https:` if src lacks scheme. Missing keys → absent. (Parser also logs AppMetrica "Episode error" when body empty.) |
| `video.sibnet.ru` | **SibnetParser** | Fetch page → regex `src: "(.*?)"` → absolute URL on `https://video.sibnet.ru` → HEAD/GET redirect (Referer = original URL as param; also `Referer: <episode url>` first) → follows to final URL with `:443` stripped → primary key `"Default"` only (an mp4 URL). |
| `sovetromantica.com` | **SovetRomanticaParser** | Fetch page → `"file":"(.*?)"` (m3u8 master URL) → directory prefix = `(.*/).*.m3u8`; fetch m3u8 text → regex `RESOLUTION=.*x(.*)\n(.*)` → keys `360p/480p/720p/1080p` = prefix + variant path. |
| `my.mail.ru` | **MailRuParser** | Extract video id from `embed/([0-9]*)` → GET `https://my.mail.ru/+/video/meta/{id}` (no redirects; capture `Set-Cookie` → stored as **cookie** `IIl11lIlI`) → JSON `meta.videos[] {key, url}` → keys `360p/480p/720p/1080p` from `key` containing 360/480/720/1080, value `"https:" + url` (mp4). |
| `www.myvi.top`, `myvi.top` | **MyviParser** | Fetch page → regex `CreatePlayer\("v=(.*?)\\u0026` → URL-decode → `"Default"` = decoded `v=` value. |
| `secvideo1.online`, `csst.online`, `sstrge.online` | **AllvideoParser** | Fetch page → `file:"(.*?)"` → if contains `[360p]url,[480p]url...` parse `\[([0-9]*p)](.*?)(,|$)`, else `"Default"`. |
| `anilibria.tv`, `new.anilib.one`, `anixart.libria.fun`, `anilibria.top` | **AniLibriaParser** | Extract `id=(\d+)&ep=(\d+)` → GET `https://anilibria.top/api/v1/anime/releases/{id}` JSON → find episode with `ordinal == ep` → keys `1080p/720p/480p` from `hls_1080/hls_720/hls_480`. Fallback (if empty): fetch episode page, regex `"s{ep}..."file":"(.*?)"` → `[360p]url,[480p]url...` with `\/`→`/`. |
| `studiomir.club`, `api.studiomir.club` | **StudioMirParser** | Extract `ani=(\d+)&ep=(\d+)` → GET `https://api.studiomir.club/api?ani={ani}&apikey=80b2d3e9c4ff27eb2e924c4d38f7daec` → JSON array `[0].players.tsm[]` → pick entry with `episode == ep` and `type == "TV"` (else first non-TR) → `hls.hls_2160/hls_1080/hls_720` → keys `2160p/1080p/720p`; fallback `"Default" = tsm.url`. |
| `vkvideo.ru`, `vk.com` | **VKVideoParser** | Parse oid/id/(hash) from `video_ext.php?oid=&id=&hash=`, `video{oid}_{id}_{hash}`, `clip...`, or `z=` param (URL-decoded). Get anonymous token: GET `https://oauth.vk.com/oauth/get_anonym_token?client_id=51552953&client_secret=qgr0yWwXCrsxA1jnRtRX&device_id=<uppercase UUID>` with VK iOS UA → token. POST form to `https://api.vk.com/method/video.get` with `anonymous_token, device_id, lang=en, v=5.244, videos={oid}_{id}[_{hash}]` (UA `com.vk.vkvideo.prod/822 (iPhone, iOS 16.7.7, iPhone10,4, Scale/2.0) SAK/1.119`) → JSON `response.items[0].files{}` keys `mp4_360/480/720/1080/1440/2160` → `360p..2160p`. Any `restriction` → fail. |
| `rutube.ru` | **RuTubeParser** | Extract id from `rutube.ru/video/private/{32hex}[?p=]`, `/video/{32hex}`, `/play/embed/{32hex}`, `/shorts/{32hex}`. Referer set `https://rutube.ru/`. GET `https://rutube.ru/api/play/options/{id}/?no_404=true&referer&pver=v2[&p=...]` (headers Referer rutube.ru, UA Chrome/86) → JSON. `detail.type == "blocking_rule"` → fail. If `detail == null && video_balancer != null`: if `live_streams.hls` non-empty → fail; else GET `video_balancer.m3u8` (Referer rutube.ru) → parse `#EXT-X-STREAM-INF` variants (`RESOLUTION`, `BANDWIDTH`), sort by bandwidth desc, quality = max(w,h) thresholds (>=3840 2160p, >=2560 1440p, >=1920 1080p, >=1280 720p, >=854 480p, >=640 360p) → each value is a media-playlist `.m3u8` URL. |
| `ok.ru`, `m.ok.ru` | **OKParser** | Fetch page → `data-options="(.*?)"` HTML-unescape (`&quot;`→`"`, `\"`→`"`, `\\`→`\`) → require `"provider":"UPLOADED_ODKL"` and not `"is_live":true` → regex all `"name":"(\w+)".*?"url":"(.*?)"` → name map `hd→720p, sd→480p, low→360p, full→1080p, quad→1440p, ultra→2160p` (skip `disallowed`, unescape `\u0026`→`&`, require starts with `http`). Values are mp4 URLs. |
| anything else | — | throws `Invalid url` → parsing failed. |

- Parser HTTP client: OkHttp, 20 s read timeout, UA `Parser.IIII11l1ll()` = pref `SIBNET_USER_AGENT` if `SIBNET_RAND_USER_AGENT` enabled and UA non-empty, else `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/86.0.4240.198 Safari/537.36`; Accept `text/html,application/xhtml+xml,...`.
- Download resolver additionally sends `Referer = parser.referer (I11ll1IlIl) or original URL` and `Cookie = parser.cookie (IIl11lIlI)`; only MailRu sets cookie; RuTube (and Sibnet HEAD) set referer internally.

### 4.3 URL patterns & transforms for iOS port
- **Direct / HLS via AVPlayer**: mp4 links (VK `mp4_*`, OK.ru, Mail.ru `https:` + path, Sibnet final URL, Myvi, Allvideo), HLS: Kodik `//...:hls:manifest.m3u8` (scheme-relative — normalise `//` → `https://`), SovetRomantica (master m3u8 itself, variants are direct media playlists), AniLibria `hls_*.m3u8` (full URL), StudioMir `hls_*`, RuTube variant `.m3u8` (URLs are absolute/relative to balancer — resolve against m3u8 URL). Some parser URLs start with `//` → prepend `https:`.
- **Headers to attach**: `Referer` = parser referer if non-empty else original episode URL; `Cookie` = parser cookie if non-empty; `User-Agent` = Chrome/96 desktop for player, parser UA for downloads. RuTube requires `Referer: https://rutube.ru/`. Mail.ru requires the meta `Set-Cookie` cookie.
- **WKWebView path (iframe embeds)**:
  - `iframe == true`: WebPlayerActivity loads `IFRAME_EMBED_URL + percentEncode(url)`; default `IFRAME_EMBED_URL = "https://anixmirai.com/iframe?url="` (pref key `IFRAME_EMBED_URL`). Encoded with `URLEncoder.encode(url, "UTF-8")` (spaces as `+`).
  - `iframe == false`: load URL directly with header `Referer: url`.
  - WebView settings: JS on, DOM storage on, database on, mixed content always allow, file access, cache default; landscape forced.
  - Ad-block: `assets/adblock.txt` lines; for `video.sibnet.ru`, `my.mail.ru`, `myvi.top`, `allvideo` hosts adblock always on; other hosts if pref `WEB_PLAYER_AD_BLOCK_ENABLED` (default true). Matching request URLs return empty `text/plain` body.
  - Navigation: only URLs whose host equals the original URL host load in WebView; any other link opens system browser. `onReceivedError`/SSL errors (except `ERR_ABORTED`) show error overlay with retry.
  - Telemetry events: "webplayer" stage errors (`ssl_error`, `webview_load_error`, `webview_http_4xx/5xx`), plus success when main frame finishes on original host.
- **Kodik iframe ad (`KodikAdActivity`)**: when Kodik link + `KODIK_IFRAME_AD` (default true) + non-premium + `!isInPip` → shows an ad WebView for ~? seconds then continues to WebPlayer/SwiftPlayer (actions 0 play, 1 download, 2 watch after ad; fields `EPISODE_VALUE`, `SELECTED_EPISODE_ACTION_VALUE`, `SELECTED_PLAYER_OR_DOWNLOADER_VALUE`). For an iOS port you can skip the ad screen unless replicating Android behaviour.
- **Release videos**: `player_url`/`url` — if YouTube link (youtu.be, youtube.com/watch|embed|shorts, youtube-nocookie, `(?:\?v=|embed/)`) → open in in-app YouTube embed; otherwise WebView with `player_url`, `iframe=false`, `Referer` = none.

---

## 5. Comments

Three comment families share the same shape and logic: **release**, **collection**, **article**. Base paths:
- Release: `release/comment/...`
- Collection: `collection/comment/...`
- Article: `article/comment/...`

### 5.1 Endpoints (prefix = `release/comment` | `collection/comment` | `article/comment`)
| Method | Path | Params / Body | Response |
|---|---|---|---|
| POST | `{prefix}/add/{embeddableId}` | body `CommentAddRequest`; `token` | `CommentAddResponse<T> { code, comment }` |
| GET | `{prefix}/{commentId}` | `token` | `T` (single comment object, **not** wrapped; path param named `releaseId`/`collectionId`/`articleId` but semantically the **comment id** — verified live) |
| GET | `release/comment/all/{releaseId}/{page}` · `collection/comment/all/{collectionId}/{page}` · `article/comment/all/{a_id}/{page}` | `sort` (1/2/3), `token` | `PageableResponse<T>` |
| GET | `article/comment/all/{a_id}/popular` | `token` | `PageableResponse<ArticleComment>` (used on article screen; article itself also loads this) |
| GET | `{prefix}/delete/{commentId}` | `token` | `CommentDeleteResponse { code }`: 2 NOT_FOUND, 3 NOT_OWNED |
| POST | `{prefix}/edit/{commentId}` | body `CommentEditRequest`; `token` | `CommentEditResponse { code }`: 2 NOT_FOUND, 3 TOO_SHORT, 4 TOO_LONG, 5 NOT_OWNED, 6 WAS_DELETED, 7 EMBEDDABLE_NOT_FOUND |
| POST | `{prefix}/process/{commentId}` | body `CommentProcessRequest`; `token` | `Response` (moderator) |
| GET | `{prefix}/all/profile/{p_id}/{page}` | `sort` (1/2/3), `token` | `PageableResponse<T>` |
| POST | `{prefix}/replies/{commentId}/{page}` | **no body**; `sort`, `token` | `PageableResponse<T>` (replies to comment) |
| GET | `{prefix}/vote/{commentId}/{vote}` | `vote` 1 or 2, `token` | `Response`: 0 ok, 2 negative vote limit, 3 insufficient account age, 402 banned |
| GET (release, collection) / POST (article) | `release|collection/comment/votes/{commentId}/{page}` · `article/comment/votes/{commentId}/{page}` | `sort` (Integer; menu index `comment_votes_sort`: **0=all (default), 1=negative, 2=positive** — model displays `menu.getItem(sort)`), `token` | `PageableResponse<Profile>` |

`CommentAddResponse.code`: `0` ok, `2` EMBEDDABLE_NOT_FOUND, `3` COMMENT_NOT_FOUND, `4` PROFILE_NOT_FOUND, `5` TOO_SHORT, `6` TOO_LONG, `7` COMMENT_LIMIT_REACHED, `8` IN_BLOCKLIST, `402` banned.

### 5.2 Request bodies (Jackson camelCase unless noted)
```jsonc
// CommentAddRequest  -> POST {prefix}/add/{id}
{ "parentCommentId": null, "replyToProfileId": null, "message": "text 5..720", "spoiler": false }
// CommentEditRequest -> POST {prefix}/edit/{commentId}
{ "message": "text", "spoiler": false }
// CommentProcessRequest -> POST {prefix}/process/{commentId} (moderator only)
{ "message": "...", "reason": null, "banReason": null, "banExpires": null,
  "is_spoiler": false, "is_deleted": false, "is_banned": false }
```
- Top-level comment on a release/collection/article: `parentCommentId = null`, `replyToProfileId = null`.
- Reply: `parentCommentId` = root/target comment id; `replyToProfileId` = profile id being replied to (nullable; null if replying to the root author directly from replies list, set when tapping "reply" on a nested reply).
- Limits: message trimmed length **5..720** chars; UI blocks send otherwise. Add success returns `comment` → inserted at top / refresh list; also app sends event bus `CommentEvent(comment, added=true)` so release page preview updates.
- `parentCommentId` (`parent_comment_id`) in JSON can be null.

### 5.3 `Comment` / `ReleaseComment` JSON (verified live)
```jsonc
// ReleaseComment (CollectionComment = same minus posted_at_episode, plus "collection";
//                  ArticleComment = same, profile is ChannelProfile, plus "article")
{
  "id": 13859967,
  "profile": {                       // ProfileCompact (ArticleComment: ChannelProfile extends it)
    "id": 136939, "login": "tinTINER", "avatar": "https://s.anixmirai.com/avatars/....jpg",
    "ban_expires": 0, "ban_reason": null, "privilege_level": 0,
    "badge_id": null, "badge_name": null, "badge_type": null, "badge_url": null,
    "is_banned": false, "is_sponsor": false, "is_verified": false
  },
  "message": "text",
  "timestamp": 1759157969,           // unix seconds
  "type": 0,
  "vote": 0,                         // current user's vote: 0 none, 1 like, 2 dislike
  "release": { /* Release (or int @id ref) */ },   // "collection" / "article" for other families
  "parent_comment_id": null,
  "vote_count": 786, "likes_count": 786,           // likes_count mirrors vote_count
  "is_spoiler": false, "is_edited": true, "is_deleted": false, "is_reply": false,
  "reply_count": 9, "can_like": true,
  "posted_at_episode": null          // Integer episode position or null (ReleaseComment only)
}
```
- `vote` semantic: `1` = like (vote_count +1, dislike −1), `2` = dislike (vote_count −1, like +2), toggling same vote removes it (+1 from dislike, −1 from like).
- Vote UI: tapping like/dislike sends `vote` 1/2; the server toggles based on existing vote; client applies local delta (0→1: +1; 0→2: −1; 1→2: −2; 2→1: +2; 1→1: 0 & −1; 2→2: 0 & +1) and updates `vote`/`vote_count`.
- Spoiler/negative: message hidden with placeholder if `is_spoiler == true` OR `vote_count <= -5`; tap reveals. Strings: `comment_spoiler_show`, `comment_spoiler_warning`, `comment_too_many_negative_votes_warning`, `comment_spoiler_too_many_negative_votes_warning`.
- Sort constants for lists (`sort` query): **1 = newest (default), 2 = oldest, 3 = popular** (menu `comments_sort`: newest, oldest, popular; state default `lI1I1lI1l = 1`).
- **GOTCHA (replies pagination)**: Retrofit declares `POST {prefix}/replies/{commentId}/{page}?sort=..`, but the repository calls `replies(commentId, 0, i, token)` where `i` is the page counter from state (`CommentRepository.I1l1I111Il(int page, long commentId)` → `api.replies(commentId, 0, page, token)`). So the app actually sends **path segment = 0 (constant)** and **query `sort` = page counter (0, 1, 2, …)**. Mirror this exact call (`POST {prefix}/replies/{commentId}/0?sort={page}&token=...`) — it is what the server accepts from 11.2. (If the server also accepts the "normal" `/{page}?sort={sort}` it is unverified; do not assume.)
- Comments list pagination: `GET .../all/{id}/{page}?sort={1|2|3}` page 0-based; append pages; "load more" when content non-empty and `size >= 20/25` (server-defined; app checks only `content.size() < 25` in some lists; comments fragment uses EndlessScroll with `total_count`).
- Load replies screen: `GET {prefix}/{commentId}` (parent) + `POST {prefix}/replies/{commentId}/0?sort=0` (first page; next pages `?sort=1`, `?sort=2`, …). UI shows parent comment from `GET {prefix}/{commentId}` above the replies list.
- Comment action menu (long press comment): "Voted" (opens votes list screen `{prefix}/votes/{commentId}/0?sort=1`), "Copy text", "Edit" (own only; dialog with message + spoiler checkbox → `edit`), "Delete" (own, or channel admin in articles), "Block/Unblock" (channel admin), "Report" (→ `ReportFragment`, uses `POST report/comment/release|collection|article` with `ReportRequest{entity_id, message, reason}`), "Process" (moderator only: `privilege_level >= 3 && author.privilege_level <= 1` → `CommentProcessDialogFragment` → `process`).
- Comment input screen args: release comments fragment = `{ID_VALUE: releaseId, EMBEDDABLE_VALUE: release}` (+ optional `COMMENT_ID_VALUE` to auto-open a reply thread). Replies fragment args: `ID_VALUE` embeddable id, `COMMENT_ID_VALUE` parent comment id, etc.

---

## 6. Collections

### 6.1 Response shapes
```jsonc
// GET collection/{id}?token  -> CollectionResponse
{ "code": 0,
  "collection": {
    "@id": 5, "id": 347068, "title": "Топ ...", "description": "...",
    "image": "https://...", "cover_animation": null,
    "creator": { /* Profile (full!) with id, login, avatar, ... */ },
    "creation_date": 1790000000, "last_update_date": 1790000000,
    "comment_count": 0, "favorites_count": 12, "is_favorite": false,
    "is_private": false, "release_count": 31, "watched_count": null,
    "releases": [ /* Release... or int @id refs; often used for preview */ ],
    "releases_preview": [ { "id": 16649, "image": "https://..." }, ... ],   // up to 3 previews
    "has_release": null,             // Boolean|null: whether release is in collection (release-context only)
    "delete": false                  // internal flag, ignore
  },
  "watching_count": 0, "plan_count": 0, "completed_count": 0, "hold_on_count": 0, "dropped_count": 0
}
// code: 0 ok, 2 INVALID_ID / not found, 3 IS_PRIVATE, 4 IS_DELETED
```
`Collection` JSON keys seen live: `@id, id, creator, title, description, image, releases, is_private, is_deleted, creation_date, last_update_date, comment_count, favorites_count, is_favorite, release_count, releases_preview` (+ `cover_animation`, `has_release`, `watched_count` when applicable).

### 6.2 Endpoints
| Method | Path | Params | Response |
|---|---|---|---|
| GET | `collection/{id}` | `token` | `CollectionResponse` |
| GET | `collection/{id}/releases/{page}` | `token` | `PageableResponse<Release>` (page 0-based, 25/page — live: id 347068 page 0 → 25 items, page 1 → 6) |
| GET | `collection/hub` | `token` | `CollectionHubResponse { code, weekly: [Collection], my: [Collection], recommended: [Collection], my_count: long }` |
| GET | `collection/all/{page}` | `previous_page`, `where`, `sort`, `token` | `PageableResponse<Collection>` (hub list; app uses `where=1`, `previous_page` = page before, `sort` from hub tabs: 3 default, 2, 1; page 0-based) |
| GET | `collection/all/profile/{p_id}/{page}` | `sort` (Integer), `release_id` (Long, nullable), `token` | `PageableResponse<Collection>` (picker calls with `sort=7`, `release_id=r` to get profile's collections for a release; profile tab uses menu sort) |
| GET | `collection/all/release/{r_id}/{page}` | `sort` (int), `friends` (Boolean, nullable), `token` | `PageableResponse<Collection>` (release page "collections" tab: filter 1 → `sort=5`, filter 2 ("friends") → `sort=1, friends=true`; page 0-based) |
| GET | `collectionFavorite/add/{id}` | `token` | `FavoriteCollectionAddResponse { code }`: 2 NOT_FOUND, 3 ALREADY_IN_FAVORITE |
| GET | `collectionFavorite/delete/{id}` | `token` | `FavoriteCollectionDeleteResponse { code }`: 2 NOT_FOUND |
| GET | `collectionFavorite/all/{page}` | `token` | `PageableResponse<Collection>` |
| GET | `collectionMy/all/release/{r_id}/{page}` | `token` | `PageableResponse<Collection>` — **my** collections for release (shown as "Мои коллекции" row on `ReleaseCollectionsFragment`; first page requested = 0; items carry `has_release`) |
| POST | `collectionMy/create` | body `CollectionCreateEditRequest`, `token` | `CollectionCreateEditResponse { code, collection }` |
| POST | `collectionMy/edit/{collectionId}` | body `CollectionCreateEditRequest`, `token` | `CollectionCreateEditResponse { code, collection }` |
| GET | `collectionMy/delete/{collectionId}` | `token` | `CollectionDeleteResponse { code }`: 2 NOT_FOUND, 3 NOT_OWNED, 4 DELETED |
| POST | `collectionMy/editImage/{collectionId}` | multipart: `image` (file part), `name` (text part) ; `token` | `CollectionEditImageResponse { code, url }`: 2 NOT_FOUND |
| GET | `collectionMy/release/add/{collectionId}` | `release_id`, `token` | `ReleaseAddCollectionResponse { code, collection }` |
| GET | `collectionMy/release/remove/{collectionId}` | `release_id`, `token` | `ReleaseRemoveCollectionResponse { code, collection }` |
| GET | `collectionMy/{id}/releases` | `token` | `PageableResponse<Release>` (no page param) |

`ReleaseAddCollectionResponse.code`: `0` ok, `2` COLLECTION_NOT_FOUND, `3` COLLECTION_NOT_OWNED, `4` INVALID_RELEASE, `5` RELEASE_ALREADY_IN_COLLECTION, `6` COLLECTION_DELETED, `7` RELEASE_LIMIT_REACHED. `ReleaseRemoveCollectionResponse.code`: `0`, `2`, `3`, `4` INVALID_RELEASE, `5` RELEASE_NOT_IN_COLLECTION, `6` COLLECTION_DELETED, `7` LAST_RELEASE (cannot remove last release).

### 6.3 Create / edit
```jsonc
// CollectionCreateEditRequest (POST collectionMy/create, collectionMy/edit/{id})
{ "title": "10..60 chars", "description": "0..5000 chars", "is_private": false, "releases": [21054, ...] }
```
- Validation (client): title length 10..60, description ≤ 5000, releases 1..100.
- `CollectionCreateEditResponse.code`: 2 INVALID_TITLE, 3 INVALID_DESCRIPTION, 4 INVALID_RELEASES, 5 COLLECTION_LIMIT_REACHED, 6 COLLECTION_NOT_FOUND, 7 COLLECTION_NOT_OWNED, 8 COLLECTION_DELETED, 9 RELEASE_LIMIT_REACHED. On success `collection` returned.
- Cover image: after create/edit call `editImage/{collectionId}` multipart (`image` jpeg/png, part `name` = file name), response `url`.
- Collection page editor submits name sanitized/trimmed (title `.trim()`), then uploads image if selected.

### 6.4 Adding a release to collections ("Смотреть позже", picker)
- There is **no dedicated "watch later" endpoint/status**. "Watch later" is simply a user-created collection (or the "В планах" profile list status=2). Release page exposes collections via the links tile → `ReleaseCollectionsFragment(release)`:
  - Top: context header with release title/poster and sorting/filter dropdown (filter 1 = "all" → `sort=5`; filter 2 = "friends" → `sort=1&friends=true`).
  - "Мои коллекции" row = `collectionMy/all/release/{r_id}/0` (collections already containing the release); "Добавить в свою коллекцию" / add tile opens **CollectionPicker** for this release.
  - Main list = `collection/all/release/{r_id}/{page}?sort=..&friends=..`; items: image, title, creator login/avatar, `release_count`, `is_favorite`, `favorites_count`.
- **CollectionPicker** (add/remove release to own collections):
  - Tab "Мои коллекции": `GET collection/all/profile/{myProfileId}/{page}?sort=7&release_id={r_id}` (server returns collections annotated with `has_release`); Tab "Поиск": `POST search/profile/collection/{p_id}/{page}` via SearchRequest (profile collection search).
  - Toggle on: `GET collectionMy/release/add/{collectionId}?release_id={r_id}` → code 0: update item from returned `collection` (`release_count`, `releases_preview`, `has_release=true`); code 5 (already in collection): mark `has_release=true`; code 7: limit reached (max 100) → show "error_collection_release_limit"; code 2/6: failure / gone.
  - Toggle off: `GET collectionMy/release/remove/{collectionId}?release_id={r_id}` → code 0: update from returned `collection`; code 5: mark `has_release=false`; code 7: "last release" → cannot remove (toast `collection_picker_last_release`); code 6: gone.
  - When the picked collection has no `release_count` client increments/decrements locally.
- **Collection favorite** (heart on collection page / row): `collectionFavorite/add|delete/{id}`; on add `code == 0 || code == 3` → `is_favorite = true` (increment `favorites_count` only on `code == 0`); delete `code == 0` → false & decrement. Returns code-only; UI uses local copy of Collection (`collection.copy()`).
- Collection comments: same engine as §5 with `collection/comment/...` prefix; CollectionComment JSON adds `"collection": {..}`.

---

## 7. Articles (mini)

| Method | Path | Params / Body | Response |
|---|---|---|---|
| GET | `article/{a_id}` | `token` | `ArticleResponse { code, article }` (`code 2` = ARTICLE_DELETED) |
| GET | `article/comment/all/{a_id}/popular` | `token` | `PageableResponse<ArticleComment>` (loaded together with article) |
| GET | `article/comment/all/{a_id}/{page}` | `sort`, `token` | `PageableResponse<ArticleComment>` |
| POST | `article/comment/add/{articleId}` | `CommentAddRequest`, `token` | `CommentAddResponse<ArticleComment>` |
| GET | `article/vote/{a_id}/{vote}` | `vote` 1 (like) or 2 (dislike), `token` | `Response` |
| POST | `article/event` | `ArticleEventRequest {type, entry_point, articles:[ids]}`, `token` | `Response` (analytics hit) |
| GET | `article/reposts/{a_id}/{page}` | `sort`, `token` | `PageableResponse<Article>` |
| GET | `article/mute/{a_id}` / `article/unmute/{a_id}` | `token` | `ArticleMuteResponse { code, is_muted? }` |
| GET | `article/edit/pinned/{a_id}` | `is_pinned`, `token` | `ArticleEditPinnedResponse` |
| POST | `article/delete/{a_id}` | `token` | `ArticleDeleteResponse` |
| POST | `article/create/{c_id}`, `article/edit/{a_id}` | `ArticleCreateEditRequest { payload: JSONString, repost_article_id: null, is_signed: false }`, `token` | `ArticleCreateEditResponse` |

`Article` JSON:
```jsonc
{ "@id": 1, "id": 123,
  "author": { "id": 1, "login": "...", "avatar": "..." },   // ProfileSlim
  "channel": { /* Channel with id, name, image, is_commenting_enabled, is_blocked, is_administrator ... */ },
  "payload": {
    "time": 1790000000000, "version": "2.26.5", "block_count": 5,
    "blocks": [ { "id": "xqbYhnftIC", "type": "paragraph", "name": "paragraph",   // live: both type & name present, equal
                  "data": { ... } } ]
  },
  "comment_count": 5, "contains_repost_article": false, "creation_date": 1790000000,
  "has_delete_enforcement": false, "last_update_date": 1790000000,
  "popular_comment": { /* PopularComment: id, message, profile, vote, vote_count, is_spoiler, timestamp, ... */ },
  "repost_article": null, "repost_count": 0, "vote": 0, "vote_count": 0,
  "is_deleted": false, "is_muted": false, "is_pinned": false, "is_signed": false }
```
Block `data` shapes (JSON names from `@JsonProperty`; verified live: paragraph, quote, media):
- `paragraph`: `{text, text_length}` — render HTML-ish text (entities like `&#x1f496;` and tags `<b>…</b>` come HTML-escaped as `\u0026#x1f496; \u003cb\u003e`; decode once, then render as attributed string/HTML; supports links, `<br>`).
- `header`: `{text, level, text_length}` — level 1..?
- `quote`: `{text, caption, alignment: "left"|"center", text_length, caption_length}` (`caption`/`caption_length` can be null).
- `delimiter`: `{}` (data has no fields).
- `list`: `{style: "unordered"|"ordered", items: [String], item_count}`.
- `media`: `{items: [{id: "uuid-string", url, hash, width, height}], item_count}` — image gallery.
- `embed`: `{hash, url, service, site_name, title, description, width, height, image, embed}` — embed card (YouTube etc.; tap opens url/embed).
- `unsupported`: `{}` — unknown block types fall back here via Jackson `@JsonTypeInfo(defaultImpl=ArticleUnsupportedBlock, property="type")`. Use `type` (fallback `name`) as discriminator.
- Preview/collapse: payload `blocks` may be a prefix of `block_count` (live: blocks=3, block_count=5 in feed list). App computes `isExpandAvailable = blocks.size() < block_count || any block expandable`; show "Читать далее" and fetch full `article/{a_id}` when blocks < block_count.
- Channel JSON (live): `{id, title, description, cover, avatar, permission, article_count, subscriber_count, creation_date, last_update_date, is_blog, is_commenting_enabled, is_article_suggestion_enabled, is_episode_channel_widget_enabled, episode_channel_widget_sort, episode_channel_widget_popularity_period, episode_channel_widget_article_count, is_linked_to_type, recent_article_count, is_verified, is_deleted, blog_profile_id, channel_badge_id, channel_badge_name, channel_badge_type, channel_badge_url, is_subscribed, is_muted, is_blocked, block_reason, block_expire_date, is_perm_blocked, is_creator, is_administrator_or_higher}`.
- Feed list items (`POST channel/{c_id}/article/all/{page}`) may have `"author": null`; `article/{id}` returns full author.
- Article screen also shows comments (popular comments from `article/comment/all/{a_id}/popular`, full list via `article/comment/all/{a_id}/{page}`), footer vote buttons (1/2 → `article/vote/{a_id}/{vote}`), reposts, share, more menu. Article comments use `CommentAddRequest` identical to release comments; replies/pagination semantics identical (§5).
- In-app article comment edit: own comment → edit dialog (message + spoiler checkbox) → `POST article/comment/edit/{commentId}`.

---

## 8. Release videos & streaming platforms

### 8.1 Endpoints (all public — no token)
| Method | Path | Params | Response |
|---|---|---|---|
| GET | `/video/release/{releaseId}` | — | `ReleaseVideosResponse { code, release, blocks: [ReleaseVideoBlock], streaming_platforms: [ReleaseStreamingPlatform], last_videos: [ReleaseVideo], can_appeal: bool }` (`code 2` = INVALID_RELEASE_ID) |
| GET | `/video/release/{releaseId}/{page}` | page 0-based | `PageableResponse<ReleaseVideo>` (more "latest videos"; page 0 == `last_videos`, pages 1.. append) |
| GET | `/video/release/{releaseId}/category/{categoryId}/{page}` | page 0-based | `PageableResponse<ReleaseVideo>` (category screen, 25/page) |
| GET | `/video/release/categories` | — | `ReleaseVideoCategoriesResponse { code, categories: [ReleaseVideoCategory{id,name}] }` |
| GET | `release/streaming/platform/{releaseId}` | — (no token) | `PageableResponse<ReleaseStreamingPlatform>` |
| GET | `releaseVideoFavorite/add/{r_id}` / `delete/{r_id}` | `token` | `FavoritesResponse { code }` |
| GET | `/releaseVideoFavorite/all/{p_id}/{page}` | `token` | `PageableResponse<ReleaseVideo>` |
| GET | `/video/profile/{p_id}/{page}` | `token` | `PageableResponse<ReleaseVideo>` |
| POST | `/video/appeal/add` | body `ReleaseVideoAppealRequest {releaseId, categoryId, title, url}`, `token` | `ReleaseVideoAppealResponse { code }`: 2 INVALID_RELEASE_ID, 3 INVALID_TITLE, 4 INVALID_CATEGORY, 5 INVALID_URL, 6 APPEAL_ALREADY_SENT, 7 TOO_MANY_APPEALS, 8 APPEAL_NOT_OWNED, 9 APPEAL_NOT_FOUND, 10 APPEAL_DISABLED |
| GET | `/video/appeal/profile/{page}` / `/video/appeal/profile/last` | `token` | `PageableResponse<ReleaseVideo>` |
| POST | `/video/appeal/delete/{appealId}` | `token` | `ReleaseVideoAppealResponse` |

### 8.2 Entities
```jsonc
// ReleaseVideoBlock
{ "category": { "id": 3, "name": "Клипы" }, "videos": [ /* ReleaseVideo up to 25 */ ] }

// ReleaseVideo
{ "@id": 2, "id": 1, "release": { /* Release or @id int */ }, "profile": { /* Profile of uploader */ },
  "category": { "id": 3, "name": "Клипы" },
  "hosting": { "id": 3, "name": "ВКонтакте", "icon": "https://i.imgur.com/kGjowMV.png" },
  "title": "", "image": "http://...", 
  "url": "https://vk.com/video-95937841_170954198",
  "player_url": "http://vk.com/video_ext.php?oid=-95937841&id=170954198&hash=b8ea6fcfd342b739",
  "timestamp": 1648408223, "is_favorite": false, "favorites_count": 89 }

// ReleaseStreamingPlatform
{ "id": 5, "release": { /* Release or @id int */ }, "name": "Crunchyroll", "icon": "https://...", "url": "https://..." }
```
- `ReleaseVideoBanner` (release `video_banners[]`): `{name, image, action_id, value, is_new}`; `action_id 0` = category (value = category id string, name used for header), `action_id 1` = URL.
- Videos screen layout (`ReleaseVideosFragment`): header (release title/poster) → streaming platforms carousel (from `streaming_platforms`, tap opens `url` in browser; `analytics_streaming_platform_open`) → blocks: section header (category name, "more" if `videos.size() >= 25` → `ReleaseVideoCategoryFragment`) + horizontal carousel of video banners (image, title, hosting icon) → separator → "Latest videos" section (page 0 from `last_videos`, more pages via `/video/release/{id}/{page}`, inline items) → appeal button if `can_appeal`.
- Play a `ReleaseVideo`: inspect `player_url` then `url`; if a YouTube link (youtu.be / youtube.com watch|embed|shorts|v, regex in `ReleaseVideoPlayer`) → open in-app YouTube embed (`EmbedActivity`); otherwise open WebPlayer with `player_url` (`iframe=false`, `Referer` none, no orientation lock). No native parser for videos.
- `release.is_tpp_disabled` hides the streaming-platforms / third-party links on the release page. Streaming platforms fragment (`ReleaseStreamingPlatformFragment`) calls `release/streaming/platform/{releaseId}` (no page param; returns a `PageableResponse`-shaped list of all platforms for the release, live `content: [], total_count: 0`) and lists icon/name/url; tap opens URL externally; when `is_tpp_disabled` the list is hidden/disabled (`streaming_platform_no_result` text).

---

## 9. Related (franchise) endpoint

| Method | Path | Params | Response |
|---|---|---|---|
| GET | `related/{relatedId}/{page}` | `token`, header **`API-Version: v2`** | `PageableResponse<Release>` |

- `relatedId` = `release.related.id`; page 0-based; header `API-Version: v2` required (app always sends `"v2"`).
- Opened from release page franchise header/action (`onSectionAction(2)`) when `related != null`; current release highlighted in the list.
- `Related` JSON: `{id, name, description, image, images, name_ru, release_count, cover_animation}` (placeholder when none: `{id:1, name:"null", image:"", name_ru:"null", release_count:0}`).

---

## 10. Misc endpoints used on these screens

- **Release badges**: `GET release/{r_id}/badges/{page}?token` → `PageableResponse<Badge>` (page 0-based; `code` ok; items `Badge`: `id, name, description, badge_url, image_url, image_small_url, image_medium_url, rarity, type (0 static, 1 animation), timestamp, is_owned, is_selected, is_showcased, ownership_percentage, is_available, category{id,name,...}, award{...}`).
- **Release report**: `POST report/release` body `ReportRequest {entity_id: releaseId, message, reason}`; reasons via `GET report/release/reasons` → `[ReportReason{id, name?}]`.
- **Comment report**: `POST report/comment/release` (also `comment/collection`, `comment/article`), reasons via `report/comment/release/reasons`, etc.
- **Report request JSON**: `{ "entity_id": <long>, "message": "text", "reason": <long reasonId> }` (note snake_case `entity_id`; Jackson `@JsonProperty("reason")` on `reasonId`).
- **Episode updates**: `GET episode/updates/{releaseId}/{page}` → `PageableResponse<EpisodeUpdate>` (page 0-based; `EpisodeUpdate`: `last_episode_update_date, last_episode_update_name, last_episode_source_update_id, last_episode_source_update_name, last_episode_type_update_id, lastEpisodeTypeUpdateName`).
- **Notification prefs for release types** (bell on hero): `GET profile/preference/notification/release/type/{releaseId}?token` → `{..., profile_release_type_notification_preferences: [{release, type{...}}]}` (app reads `.profile_release_type_notification_preferences[].type.id`); `POST profile/preference/notification/release/type/edit?token` body `ProfileReleaseTypeNotificationPreferencesEditRequest { "release_id": long, "profile_release_type_notification_preferences": [typeId, ...] }` — bell opens ChooseTypeDialog (types with `is_sub`, `pinned`; sorted by episodes desc), pre-selected from GET; on save update `profile_release_type_notification_preference_count` and `is_release_type_notifications_enabled` locally (and re-fetch release).
- **Continue watching / last watched local cache** (`LastWatchedEpisode` Room entity): fields `releaseId, releaseTitle, releaseImage, typeId, typeName, sourceId, sourceName, episodeId, episodePosition (int), episodeName, timestamp, dismissed`. `Episode` local cache: `id, releaseId, sourceId, name, url, iframe, position, playbackPosition (ms), playbackDuration (ms), addedDate, isFiller, isWatched, quality`.
- **Local "watched" DB semantics**: `is_watched` from server list is applied; marking watched optimistically flips `is_watched`; `playbackPosition` resets on unwatch.

---

## 11. Quick reference: enums & magic values

| Domain | Values |
|---|---|
| Response codes | 0 ok, 1 fail, 401 invalid token, 402 banned, 403 perm banned |
| Release status id | 1 Вышел, 2 Онгоинг, 3 Анонс |
| Release category id | 1 Сериал, 2 Фильм |
| age_rating | 1→0+, 2→6+, 3→12+, 4→16+, 5→18+ |
| profile_list_status | 0 нет, 1 Смотрю, 2 В планах, 3 Просмотрено, 4 Отложено, 5 Брошено |
| Release vote (`vote` path) | 1..5; remove via `release/vote/delete/{r_id}` |
| Comment sort | 1 newest (default), 2 oldest, 3 popular |
| Comment vote (param) | 1 like, 2 dislike; Comment.vote: 0 none, 1 like, 2 dislike; recompute count locally (see §5.3) |
| Comment votes-list sort | 0 all (default), 1 negative, 2 positive (menu index) |
| Episode list sort | 1 asc (default), 2 desc |
| Player ids | 0 ask, 1 WebPlayer, 2 SwiftPlayer (+legacy), 3 third-party, 4 AnixPlayer |
| Quality keys (fixed order) | `Default`, `360p`, `480p`, `720p`, `1080p`, `1440p`, `2160p` |
| Video banner action_id | 0 → category (value=id, name=title), 1 → URL in `value` |
| Article block `type`/`name` | `paragraph`, `header`, `quote`, `delimiter`, `list`, `media`, `embed`, `unsupported` |
| Embed page (iframe) | `IFRAME_EMBED_URL` default `https://anixmirai.com/iframe?url=` + URL-encoded episode url |
| Related header | `API-Version: v2` |
| Collection limits | title 10..60, description ≤ 5000, releases 1..100, page size 25 |
| Comment limits | message 5..720 chars (trimmed) |

---

## 12. Implementation gotchas checklist (Swift)
1. Decode `@id` identity refs: nested `release`/`source`/`profile`/`collection`/`channel` may be `Int` instead of object → custom `decodeIfPresent` with `try? Int` fallback, or ignore nested ref fields.
2. `comments_count` and `comment_count` both exist on Release; use `comment_count`. `episode_last_update.lastEpisodeTypeUpdateName` is camelCase while its siblings are snake_case.
3. Nullable ints: `your_vote`, `profile_list_status`, `episodes_released`, `episodes_total`, `last_view_episode`; treat null as 0/nil; when decoding `Release` for optimistic edit, keep optional `your_vote`.
4. Page indices are 0-based everywhere; `total_page_count` unreliable (0 in live) → rely on `content.count`/empty.
5. Release screen must re-fetch full release after vote add/delete and after adding a comment from the input row.
6. Kodik: never pass raw `kodikplayer.com/seria/...` to AVPlayer (iframe HTML). Either WKWebView (`IFRAME_EMBED_URL + encode(url)`) or parser flow (episode/target signed URL → `kodikres.com/api/video-links` → `...:hls:manifest.m3u8`), with `Referer` of original URL and Chrome UA. `kodikres` request needs exact URL transformation: take URL before `?d=`, drop `?`, replace `https://`→`//`; append `&d=` + everything after `d=`.
7. Normalise scheme-relative URLs (`//host/...` → `https://host/...`) before AVURLAsset.
8. RuTube needs `Referer: https://rutube.ru/`; Mail.ru needs the `Set-Cookie` from `/+/video/meta/{id}`; VK requires the two-step anonymous token + `video.get` (iOS UA string) — heavy for an iOS port, consider WKWebView fallback for VK/RuTube if parser breaks.
9. Replies endpoint quirk: app sends `POST {prefix}/replies/{commentId}/0?sort={page}&token=…` — path segment is constant `0`, and the query param `sort` carries the page counter (0, 1, 2, …). This is what the repository does (`replies(commentId, 0, page, token)` against `@POST(".../replies/{commentId}/{page}")` with `@Query("sort") int sort`). Mimic exactly; do not "fix" it to `/{page}?sort={sort}` unless verified against the server.
10. Comments voting: sending the same vote toggles it off; client must mirror server-side toggle math in §5.3 (do not simply ±1).
11. Collection release add/remove responses include the updated `collection` (use `release_count`, `releases_preview`, `last_update_date`), while `has_release` comes from `collection/all/profile/{p_id}/{page}?release_id=`.
12. WebView player: `Referer` header can only be set on the initial `loadUrl(url, headers)`; iframe embeds go through anixmirai iframe proxy; keep ad-block list + host-locked navigation.
13. All API `POST` bodies are JSON; `token` is always a query param (never in the body).

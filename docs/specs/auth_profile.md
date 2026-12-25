# AnixArt API / behavior spec — Auth, Profile, Lists/Bookmarks, Settings

Source of truth: decompiled `com.swiftsoft.anixartd` (Retrofit interfaces + DTOs + presenters/fragments) and live checks against `https://api-s.anixsekai.com/` (no account was created). Written for a Swift reimplementation.

---

## 0. Global conventions

- **Base URL (live):** `https://api-s.anixsekai.com/` (trailing slash). Paths below are relative. `Prefs.BASE_URL` (web) defaults to `https://anixart-app.com/` and is separate from API base.
- **Auth:** no `Authorization` header. Authenticated endpoints take **`?token=<TOKEN>` query param** (even POST/multipart requests). Anonymous calls use `token=` empty.
- **Envelope:** every response is JSON with `code: Int`. HTTP status is normally 200 even for errors (verify `code`, not HTTP status).
  - `0` = SUCCESSFUL, `1` = FAILED, `401` = INVALID_TOKEN, `402` = BANNED, `403` = PERM_BANNED.
- **Serialization:** Jackson. Default snake_case for DTO fields that have `@JsonProperty`; **exceptions are camelCase** and are called out below (most important: `profileToken`, `codeTimestampExpires`, `timestampExpires` (restore), `sponsorshipExpires` inside `Profile`, request bodies for social/edit, etc.). Unknown JSON properties are ignored. Null fields are typically omitted by the server.
- **Form encoding:** `auth/*` endpoints (except `auth/firebase` and QR token calls) are `application/x-www-form-urlencoded` (`@FormUrlEncoded` + `@Field`). `@Field` values that are `null` are omitted.
- **Timestamps:** Unix seconds (int64). `code_time_left` is in seconds.
- **Paging:** 0-based pages, page size **25**. `PageableResponse<T>` JSON: `{code, content:[T], total_count:int64, total_page_count:int, current_page:int}`. **`total_page_count` is the index of the last page** (0-based), not the count: total 2 → 0; total 40 → 1; total 99 → 3 (verified live). Has-more ⇔ `current_page < total_page_count` (client additionally stops when a page returns < 25 items).
- **Error-code style:** DTO constants are offsets from 0; `isSuccess()` is `code == 0`. Client treats missing `profile`/`profileToken` on a code-0 auth response as failure.

---

## 1. Auth

### 1.1 Endpoints (`AuthApi`)

| Method / path | Encoding | Fields (form) / params | Response |
|---|---|---|---|
| `POST auth/signIn` | form | `login`, `password` | `SignInResponse` |
| `POST auth/checkLogin` | form | `login` | `CheckLoginResponse` |
| `POST auth/signUp` + header `X-Long-Code: 1` | form | `login`, `email`, `password` | `SignUpResponse` |
| `POST auth/verify` | form | `login`, `email`, `password`, `vkAccessToken`, `googleIdToken`, `telegramIdToken`, `yandexAccessToken`, `hash`, `code` | `VerifyResponse` |
| `POST auth/resend` + `X-Long-Code: 1` | form | `login`, `email`, `password`, `vkAccessToken`, `googleIdToken`, `telegramIdToken`, `yandexAccessToken`, `hash` | `ResendResponse` |
| `POST auth/restore` + `X-Long-Code: 1` | form | `data` (login or email) | `RestoreResponse` |
| `POST auth/restore/verify` | form | `data`, `password` (NEW password), `hash`, `code` | `RestoreVerifyResponse` |
| `POST auth/restore/resend` + `X-Long-Code: 1` | form | `data`, `password` (new password), `hash` | `RestoreResendResponse` |
| `POST auth/vk` | form | sign-in: `vkAccessToken`; sign-up (+`X-Long-Code: 1`): `login`, `email`, `vkAccessToken` | `VkResponse` |
| `POST auth/google` | form | sign-in: `googleIdToken`; sign-up (+`X-Long-Code: 1`): `login`, `email`, `googleIdToken` | `GoogleResponse` |
| `POST auth/telegram` | form | sign-in: `telegramIdToken`; sign-up (+`X-Long-Code: 1`): `login`, `email`, `telegramIdToken` | `TelegramResponse` |
| `POST auth/yandex` | form | sign-in: `yandexAccessToken`; sign-up (+`X-Long-Code: 1`): `login`, `email`, `yandexAccessToken` | `YandexResponse` |
| `POST auth/firebase?token=` | — | token query | `FirebaseResponse` (`{code, topicName}`) — push topic after login |
| `POST auth/qr/create` | form | `device` | `QrAuthResponse` (no token) |
| `POST auth/qr/status` | form | `key`, `secret` | `QrAuthResponse` (no token) |
| `POST auth/qr/open?token=` | form | `key` | `QrAuthResponse` (auth) |
| `POST auth/qr/confirm?token=` | form | `key`, `pin` | `QrAuthResponse` (auth) |
| `POST auth/qr/decline?token=` | form | `key` | `QrAuthResponse` (auth) |

`X-Long-Code: 1` is required on sign-up/restore/resend/social-sign-up (server may then use a 5-digit code). Code input UI accepts length 4 or 5 (`code_length` clamped: accepted only if 4 ≤ len < 6, default 4).

### 1.2 Sign in (`POST auth/signIn`)

- **No client-side hashing/encryption.** The plain password string (`String.valueOf(EditText.getText())`) is sent as `password`; `login` is sent verbatim (can be login or email).
- Client validation: login non-empty; password non-empty and **≤ 32 chars**. No trim / lowercase applied.
- Success (`code==0` with non-null `profile` and `profileToken`): persist session (see 1.9) and go to main.
- Errors: `2` = INVALID_LOGIN (user not found), `3` = INVALID_PASSWORD. Invalid token `401` → force logout.
- Live invalid example: `{"code":2,"profile":null,"profileToken":null}`.

### 1.3 Sign up → verify code

1. Collect `login` (3–20 chars, raw), `email` (spaces stripped, e.g. `" "` removed; raw otherwise), `password` (6–32 chars; repeat must match). Client also live-checks login availability via `auth/checkLogin` while typing (only when 3 ≤ len ≤ 20).
2. `POST auth/signUp` (form `login`, `email`, `password`, header `X-Long-Code: 1`).
3. `SignUpResponse` handling:
   - `code == 0` **or** `code == 7` (CODE_ALREADY_SEND): proceed to verify screen with `login, email, password, hash` (hash may be `""`), `code_time_left` and `code_length`. For code 7 show a “code already sent” notice first.
   - errors: `2` INVALID_LOGIN (bad login format/length), `3` INVALID_EMAIL, `4` INVALID_PASSWORD, `5` LOGIN_ALREADY_TAKEN (+`suggested_logins`), `6` EMAIL_ALREADY_TAKEN, `8` CODE_CANNOT_SEND, `9` EMAIL_SERVICE_DISALLOWED, `10` TOO_MANY_REGISTRATIONS.
4. **Verify screen** keeps: `login, email, password, vkAccessToken, googleIdToken, telegramIdToken, yandexAccessToken, hash, expiresAt, codeLength`. Shows masked email (`auth_verify_code_sent_to`).
   - On OTP complete (`code` up to 5 digits) calls `POST auth/verify` with all 9 fields (unused tokens omitted/null).
   - `code==0` and `profile`/`profileToken` non-null → persist session → main.
   - Verify errors: `2` INVALID_LOGIN, `3` INVALID_EMAIL, `4` INVALID_PASSWORD, `5` LOGIN_ALREADY_TAKEN (+suggestions), `6` EMAIL_ALREADY_TAKEN, `7` CODE_INVALID, `8` CODE_EXPIRED (client shows “expired” if local timer still > 0, else “code rejected”), `9` INVALID_HASH, `10` EMAIL_SERVICE_DISALLOWED, `11` TOO_MANY_REGISTRATIONS.
5. **Resend** (verify screen): only allowed when local countdown expired (`nowSec >= expiresAt`); otherwise just show “code still actual”. Calls `POST auth/resend` with the same 8 fields (no code). `ResendResponse`: success → restart timer (`code_time_left`, `code_length`); `6` CODE_CANNOT_SEND; `2` INVALID_LOGIN, `3` INVALID_EMAIL, `4` INVALID_PASSWORD, `5` INVALID_HASH.
- **`hash`** is an opaque server-issued token (from SignUpResponse / Provider responses / RestoreResponse) that binds the pending verification; echo it back verbatim to `verify`, `resend`, `restore/verify`, `restore/resend`. Never compute it client-side.
- Code timestamps: `expiresAt = nowEpochSeconds + code_time_left` (if `code_time_left` null, fall back to response `codeTimestampExpires`, else 0).

### 1.4 Restore (forgot password)

1. `RestoreFragment` inputs: `data` (login or email, non-empty), new password + repeat (6–32 each, must match). Calls `POST auth/restore` form `data` (header `X-Long-Code: 1`).
2. `RestoreResponse`: `code 0` or `code 3` (CODE_ALREADY_SEND; show “already sent” dialog) → go to RestoreVerify screen with `data, password, hash, expiresAt, codeLength`. Errors: `2` PROFILE_NOT_FOUND, `4` CODE_CANNOT_SEND.
3. `RestoreVerifyFragment`: fields `data, password, hash, expiresAt, codeLength`; on OTP complete calls `POST auth/restore/verify` form `data, password, hash, code`.
   - Success → persist session (`profile`, `profileToken`) → main.
   - Errors: `2` PROFILE_NOT_FOUND, `3` INVALID_PASSWORD (new password rejected by policy), `4` CODE_INVALID (+`attempts_left`; if `attempts_left` null/non-zero show attempts left, if 0 show attempts exhausted with timer), `5` CODE_EXPIRED, `6` INVALID_HASH.
4. Resend: only when timer expired; `POST auth/restore/resend` form `data, password, hash` (+ header). Success updates timer; `4` CODE_CANNOT_SEND; `2` PROFILE_NOT_FOUND, `3` INVALID_HASH.
- Live error shapes: restore → `{"code":2,"hash":"","codeTimestampExpires":0}`; restore/resend → `{"code":2,"timestampExpires":0}` (note camelCase keys!).

### 1.5 `auth/checkLogin`

- Form `login`. Client only calls for logins 3–20 chars (returns empty observable outside).
- Response `{code, available: Bool, suggested_logins?: [String]}` (field `suggested_logins`).
- Live: short login → `{"code":2,"available":false}`; taken login → `{"code":0,"available":false,"suggested_logins":["Anixart-nyan",...]}`; free login → `{code:0, available:true}`. `2` = INVALID_LOGIN (format). Used on sign-up (availability + suggestions) and change-login screen.

### 1.6 Social provider auth (VK / Google / Telegram / Yandex)

- Sign-in: `POST auth/<provider>` with only the provider token field. `code 3` NOT_REGISTERED means “no account, go to sign-up” (client then asks for login/email and calls the same path as sign-up with `login,email,<providerToken>` + `X-Long-Code: 1`).
- `GoogleResponse` codes: `2` INVALID_REQUEST, `3` NOT_REGISTERED, `4` INVALID_LOGIN, `5` INVALID_EMAIL, `6` LOGIN_ALREADY_TAKEN, `7` EMAIL_ALREADY_TAKEN, `8` EMAIL_CHANGED, `9` EMAIL_CHANGED_AND_CODE_ALREADY_SEND, `10` EMAIL_SERVICE_DISALLOWED, `11` TOO_MANY_REGISTRATIONS.
- `VkResponse` / `TelegramResponse` / `YandexResponse` codes: `2` INVALID_REQUEST, `3` NOT_REGISTERED, `4` INVALID_LOGIN, `5` INVALID_EMAIL, `6` LOGIN_ALREADY_TAKEN, `7` EMAIL_ALREADY_TAKEN, `8` CODE_ALREADY_SEND, `9` EMAIL_SERVICE_DISALLOWED, `10` TOO_MANY_REGISTRATIONS. `YandexResponse` also carries `email`.
- Response fields: `profile`, `profileToken` (sign-in success), `hash` (sign-up pending), `code_length`, `code_time_left`, `codeTimestampExpires`, `suggested_logins`, `email` (Yandex).
- After social sign-up success → verify screen with the provider token in the corresponding slot; `auth/verify`/`auth/resend` send that token instead of password. (In VK/Telegram/Yandex sign-up presenters the login is lowercased; plain sign-up is not.)

### 1.7 QR sign-in

1. **Device A (not logged in, e.g. TV):** `POST auth/qr/create` form `device` = `"<Build.MANUFACTURER> <Build.MODEL>"`. No token.
   - Response: `key`, `secret`, `pin` (4 digits), `expires_in` (sec, default 600 if null/≤0), `poll_interval` (sec, default 3; clamped min 2). Live: `{"code":0,"key":"...","secret":"...","pin":"9579","expires_in":600,"poll_interval":3}`.
   - Show QR code whose content is `BASE_URL + "/sign-in/qr?key=" + key` (e.g. `https://anixart-app.com/sign-in/qr?key=...`) and the PIN (“Код для телефона: 1234”).
   - Poll `POST auth/qr/status` form `key`, `secret` every `poll_interval` seconds until expiry (`now + expires_in + 2*poll_interval`). Response on success: `{code:0, status}`; `status` values: `0` WAITING, `1` SCANNED (show “link opened”), `2` CONFIRMED → response also has `profile` + `profileToken` → persist session. Error codes: `2` EXPIRED (refresh QR), `3` DECLINED (refresh), `4` TOO_MANY_ATTEMPTS (refresh), `6` TOO_MANY_REQUESTS. Other non-zero → error.
2. **Device B (logged in):** scans QR / opens `.../sign-in/qr?key=...`, extracts `key`.
   - `POST auth/qr/open?token=` form `key` → shows device name, `country_code`, `attempts_left`. Codes: `4` → blocked (too many attempts), non-zero/other → expired/failed.
   - User enters the 4-digit PIN shown on Device A → `POST auth/qr/confirm?token=` form `key`, `pin` → `QrAuthResponse`; success confirmed; `5` PIN_INVALID (+`attempts_left`); `4` blocked.
   - Decline → `POST auth/qr/decline?token=` form `key`; success → declined.
- `QrAuthResponse` fields: `code`, `status`, `key`, `secret`, `pin`, `device`, `country_code`, `expires_in`, `poll_interval`, `attempts_left`, `profile`, `profileToken` (camelCase).

### 1.8 What is stored after login (`AuthRepository.IIII11l1ll`)

SharedPreferences `com.swiftsoft.anixartd.prefs`:
- `TOKEN` (string) — API token from `profileToken.token`
- `ID` (long) — `profile.id`
- `PRIVILEGE_LEVEL_ID` (long) — `profile.privilegeLevel`
- `RATING_SCORE` (int) — `profile.ratingScore`
- `IS_GUEST` (bool) = `false`
- Local `User` table row: `name = profile.login`, `avatar = profile.avatar` (used for offline header).
- Nothing else of the Profile object is persisted (profile is re-fetched from `profile/{id}`).

Token read: `Prefs.l111Il11l1()` → `TOKEN` (default `""`). Guest flag `Prefs.lI1II1Ill1()` → `IS_GUEST` (default false). Other MainPresenter `profile/info` side-stores: `CHANNEL_ID` (`channel_id`), `SPONSORSHIP_EXPIRES`, `IS_SPONSOR`, plus the same privilege/rating keys.

`ChangePasswordResponse` success returns a new **`token`**; client overwrites `TOKEN` with it. Change-login success updates local `User.name` (token unchanged).

### 1.9 Auth response field/code reference

| DTO | Extra fields besides `code` | Constants |
|---|---|---|
| `SignInResponse` | `profile`, `profileToken` | INVALID_LOGIN=2, INVALID_PASSWORD=3 |
| `CheckLoginResponse` | `available`, `suggested_logins` | INVALID_LOGIN=2 |
| `SignUpResponse` | `hash`, `code_length`, `code_time_left`, `codeTimestampExpires`, `suggested_logins` | INVALID_LOGIN=2, INVALID_EMAIL=3, INVALID_PASSWORD=4, LOGIN_ALREADY_TAKEN=5, EMAIL_ALREADY_TAKEN=6, CODE_ALREADY_SEND=7, CODE_CANNOT_SEND=8, EMAIL_SERVICE_DISALLOWED=9, TOO_MANY_REGISTRATIONS=10 |
| `VerifyResponse` | `profile`, `profileToken`, `suggested_logins` | INVALID_LOGIN=2, INVALID_EMAIL=3, INVALID_PASSWORD=4, LOGIN_ALREADY_TAKEN=5, EMAIL_ALREADY_TAKEN=6, CODE_INVALID=7, CODE_EXPIRED=8, INVALID_HASH=9, EMAIL_SERVICE_DISALLOWED=10, TOO_MANY_REGISTRATIONS=11 |
| `ResendResponse` | `code_length`, `code_time_left`, `timestampExpires` (camelCase; = fallback expiry) | INVALID_LOGIN=2, INVALID_EMAIL=3, INVALID_PASSWORD=4, INVALID_HASH=5, CODE_CANNOT_SEND=6 |
| `RestoreResponse` | `hash`, `code_length`, `code_time_left`, `codeTimestampExpires` | PROFILE_NOT_FOUND=2, CODE_ALREADY_SEND=3, CODE_CANNOT_SEND=4 |
| `RestoreVerifyResponse` | `profile`, `profileToken`, `attempts_left` | PROFILE_NOT_FOUND=2, INVALID_PASSWORD=3, CODE_INVALID=4, CODE_EXPIRED=5, INVALID_HASH=6 |
| `RestoreResendResponse` | `code_length`, `code_time_left`, `timestampExpires` | PROFILE_NOT_FOUND=2, INVALID_HASH=3, CODE_CANNOT_SEND=4 |
| `QrAuthResponse` | see 1.7 | EXPIRED=2, DECLINED=3, TOO_MANY_ATTEMPTS=4, PIN_INVALID=5, TOO_MANY_REQUESTS=6; status WAITING=0, SCANNED=1, CONFIRMED=2 |

`ProfileToken` JSON: `{ "id": <long>, "token": "<string>" }`. `CodeInputResponse` mixin fields: `code_length` (int), `code_time_left` (long, seconds), `codeTimestampExpires` (long; camelCase, absolute fallback). Live examples confirm omission of null fields.

---

## 2. Profiles

### 2.1 Endpoints (`ProfileApi`, `ProfileSocial`, badges, friends, blocklist, health)

| Method / path | Auth | Notes |
|---|---|---|
| `GET profile/info?token=` | yes | `ProfileInfoResponse` — own account flags used by MainPresenter (ban state, channelId, privilege, rating, sponsor) |
| `GET profile/{id}?token=` | optional | `ProfileResponse` `{code, profile, is_my_profile}`; works anonymously (`is_my_profile=false`). Token optional for personalization (`is_my_profile`, `friend_status`, etc.) |
| `GET profile/social/{id}?token=` | yes | `ProfileSocialResponse`; live returns `{"code":401}` anonymously even for public profiles |
| `POST profile/process/{id}?token=` | moderator | body `ProfileProcessRequest`; response `Response` |
| `GET profile/login/history/all/{id}/{page}?token=` | yes | `PageableResponse<ChangeLogin>` (login change history) |
| `POST profile/preference/login/history/delete?token=` | yes | clears login-change history (`Response`) |

`ProfileInfoResponse` JSON: `code`, `ban_expires`, `channel_id` (nullable), `is_banned`, `is_perm_banned`, `is_sponsor`, `privilege_level`, `rating_score`, `sponsorship_expires`. (Live shape not checked — needs token.)

### 2.2 Profile JSON model (`Profile`, key fields; unknown keys ignored)

- Identity: `id` (int64), `login`, `avatar`, `avatar_animation` (nullable), `status`, `badge` (object|null), `roles` (array), `last_activity_time`, `register_date`, `is_verified`, `is_online`, `privilege_level`, `rating_score`.
- External links (also separate social endpoint): `vk_page`, `tg_page`, `inst_page`, `tt_page`, `discord_page`.
- Counts: `watching_count`, `plan_count`, `completed_count`, `hold_on_count`, `dropped_count`, `favorite_count`, `comment_count`, `collection_count`, `video_count`, `friend_count`, `watched_episode_count`, `watched_time`, `badge_count`.
- Lists: `friends_preview` ([Profile]), `collections_preview` ([Collection]), `comments_preview`, `release_videos_preview`, `badges_preview` ([Badge]), `watch_dynamics`, `history` ([Release]), `votes` ([Release]), `preferred_genres`, `preferred_audiences`, `preferred_themes`.
- Flags/states: `is_banned`, `is_perm_banned`, `ban_expires`, `ban_reason`, `is_deleted`, `is_sponsor`, `sponsorshipExpires` (**camelCase — no annotation on field! verified live**), `is_incognito`, `is_vk_bound`, `is_google_bound`, `is_telegram_bound`, `is_yandex_bound`, `is_social`, `is_comment_notifications_enabled`, `is_episode_notifications_enabled`, `is_first_episode_notification_enabled`, `is_blocked`, `is_me_blocked`, `is_stats_hidden`, `is_counts_hidden`, `is_social_hidden`, `is_friend_requests_disallowed`, `is_deletion_requested`, `deletion_requested_at`, `deletion_delete_at`, `is_login_changed`. Block-list entry timestamp is JSON **`added_date`** (Java field `blockListAddedDate`).
- Legacy badge fields (may be absent): `badge_id`, `badge_name`, `badge_type`, `badge_url`.
- Theme (flattened on Profile; all snake_case): `theme_enabled`, `theme_gradient_start_color`, `theme_gradient_end_color`, `theme_gradient_angle`, `theme_icon_res_name`, `theme_icon_url`, `theme_icon_color`, `theme_icon_alpha`, `theme_icon_density`, `theme_icon_size`, `theme_animation_enabled`, `theme_animation_speed`, `theme_background_url`, `theme_background_mode`, `theme_background_alpha`.
- `friend_status`: enum **string** or null: `"PENDING_FIRST_SECOND"`, `"PENDING_SECOND_FIRST"`, `"FRIEND"` (Java enum values 0,1,2; null if none).
- `pinned_section_id`: int (0 default).
- Extra keys present on live server but absent from this APK's DTO (ignore): `subscription_count`, `is_private`, `is_bookmarks_transferred`, `is_sponsor_transferred`, `episode_channel_widgets_hidden`, `is_release_type_notifications_enabled`, `is_related_release_notifications_enabled`, `is_report_process_notifications_enabled`, `is_my_collection_comment_notifications_enabled`, `is_article_notifications_enabled`, `is_my_article_comment_notifications_enabled`.

`ProfileResponse` JSON: `{code, profile:{...}, is_my_profile: Bool}`.
`ProfileSocialResponse` JSON: `{code, vk_page, tg_page, inst_page, tt_page, discord_page}` (all strings default `""`).

### 2.3 Editing own profile (`ProfilePreferenceApi`)

All take `?token=`. JSON bodies are `application/json`; forms are `x-www-form-urlencoded`.

| Endpoint | Body / fields | Response & notes |
|---|---|---|
| `GET profile/preference/my` | — | `ProfilePreferenceResponse` (see 4.1) |
| `POST profile/preference/status/edit` | `{"status":"..."}` (trimmed; empty clears; max 80 chars client-side; `ProfileFragment` dialog) | `ProfilePreferenceResponse`; `ProfilePreferenceFragment` sends only if changed |
| `GET profile/preference/social` | — | `ProfileSocialResponse` |
| `POST profile/preference/social/edit` | `{"vkPage","tgPage","instPage","ttPage","discordPage"}` (**camelCase**) | `SocialEditResponse`: 2 INVALID_VK, 3 INVALID_TG, 4 INVALID_INST, 5 INVALID_TT, 6 INVALID_DISCORD. Client sends full URLs: VK `https://vk.com/<x>`, TG `https://t.me/<x>`, TikTok `https://tiktok.com/@<x>`, Instagram `https://instagram.com/<x>`; empty stays `""` |
| `POST profile/preference/avatar/edit?token=` (multipart) | part `image` = file (any `image/*`); part `name` = `text/plain` RequestBody, empty in the app | `ProfilePreferenceResponse` (updated avatar/badge) |
| `GET profile/preference/avatar/delete` | — | `ProfilePreferenceResponse` |
| `POST profile/preference/themes/edit` | `{"id": <long>}` (theme id; 1 = AUTO, 2 = no theme) | `ProfileSelectThemeResponse`: `{code, theme}`; 2 THEME_NOT_FOUND, 3 THEME_NOT_AVAILABLE |
| `POST profile/preference/section/edit` | `{"id": <int>}` pinned section 0..5 | `Response` (code 2 = INVALID_SECTION_ID per `ProfileSelectPinnedSectionResponse`) |
| `GET profile/preference/privacy/incognito/edit` | — (toggles incognito) | `Response` |
| `POST profile/preference/privacy/counts/edit` | `{"permission": int}` | `Response` |
| `POST profile/preference/privacy/social/edit` | `{"permission": int}` | `Response` |
| `POST profile/preference/privacy/stats/edit` | `{"permission": int}` | `Response` |
| `POST profile/preference/privacy/friendRequests/edit` | `{"permission": int}` | `Response` |
| `POST profile/preference/episode-widget/edit?hidden=true|false&token=` | no body (query only) | `Response` |
| `POST profile/preference/login/info` | no body | `ChangeLoginInfoResponse`: `is_change_available`, `last_change_at`, `next_change_available_at`, `login`, `avatar` |
| `POST profile/preference/login/change?login=<new>&token=` | **query param**, no body | `ChangeLoginResponse`: `suggested_logins`; 2 INVALID_LOGIN, 3 LOGIN_ALREADY_TAKEN (+suggestions), 4 TIME_LIMIT |
| `POST profile/preference/password/change` (form) | `current`, `new` | `ChangePasswordResponse` `{code, token}`; 2 INVALID_PASSWORD (new), 3 INVALID_CURRENT_PASSWORD. New password 6–32 chars. On success store `token` as new auth token |
| `POST profile/preference/email/change` (form) | `current_email`, `current_password`, `new_email`; **header `API-Version: v2`** | `ChangeEmailResponse`: `hash`, `timestamp_expires` (snake; absolute Unix expiry seconds); 2 INVALID_PASSWORD, 3 INVALID_OLD_EMAIL, 4 INVALID_EMAIL, 5 EMAIL_ALREADY_TAKEN, 6 CODE_ALREADY_SEND (still proceed to verify), 7 CODE_CANNOT_SEND |
| `POST profile/preference/email/resend` (form) | `new_email`, `current_email`, `current_password`, `hash` | `ChangeEmailResendResponse`: `timestamp_expires`; 2 INVALID_PASSWORD, 3 INVALID_OLD_EMAIL, 4 INVALID_HASH, 5 CODE_CANNOT_SEND |
| `GET profile/preference/email/verify` | query `new_email`, `code` (int), `hash`, `token` | `ChangeEmailVerifyResponse`: 2 INVALID_EMAIL, 3 CODE_INVALID, 4 CODE_EXPIRED, 5 INVALID_HASH, 6 EMAIL_ALREADY_TAKEN |
| `POST profile/preference/google/bind` (form) | `idToken` | `GoogleBindResponse`: 2 INVALID_REQUEST, 3 GOOGLE_ALREADY_BOUND |
| `POST profile/preference/google/unbind` | — | `GoogleUnbindResponse`: 2 GOOGLE_NOT_BOUND |
| `POST profile/preference/telegram/bind` (form) | `idToken` | `TelegramBindResponse`: 2 INVALID_REQUEST, 3 TELEGRAM_ALREADY_BOUND |
| `POST profile/preference/telegram/unbind` | — | `TelegramUnbindResponse`: 2 TELEGRAM_NOT_BOUND |
| `POST profile/preference/vk/bind` (form) | `accessToken` | `VkBindResponse`: 2 INVALID_REQUEST, 3 VK_ALREADY_BOUND |
| `POST profile/preference/vk/unbind` | — | `VkUnbindResponse`: 2 VK_NOT_BOUND |
| `POST profile/preference/yandex/bind` (form) | `accessToken` | `YandexBindResponse`: 2 INVALID_REQUEST, 3 YANDEX_ALREADY_BOUND |
| `POST profile/preference/yandex/unbind` | — | `YandexUnbindResponse`: 2 YANDEX_NOT_BOUND |

Privacy mapping (from `arrays.xml`):
- `privacyStats`, `privacyCounts`, `privacySocial` (`permission`): **0 = all users, 1 = friends only, 2 = only me**.
- `privacyFriendRequests`: **0 = everyone, 1 = nobody**.
- `is_incognito` is a plain toggle endpoint; `Profile.is_stats_hidden/is_counts_hidden/is_social_hidden/is_friend_requests_disallowed` reflect restrictions.
- `ProfilePreferenceResponse.availableThemes` = `[{id, name}]`; `selectedThemeId`; `pinnedSectionId` (nullable).
- Pinned section values (0..5): 0 Статистика, 1 Оценки релизов, 2 Коллекции, 3 Комментарии, 4 Видео, 5 Значки.

### 2.4 Friends (`ProfileFriendApi`) — all GET, token required

| Path | Response |
|---|---|
| `profile/friend/all/{id}/{page}` | `PageableResponse<Profile>` |
| `profile/friend/recommendations` | `PageableResponse<Profile>` |
| `profile/friend/requests/in/{page}`, `.../out/{page}` | `PageableResponse<Profile>` |
| `profile/friend/requests/in/last?count=8`, `.../out/last?count=8` | `PageableResponse<Profile>` (hub shows up to 8) |
| `profile/friend/request/send/{id}` | `SendFriendRequestResponse {code, friend_status}` — 2 REQUEST_CONFIRMED (accepts incoming request), 3 REQUEST_SENT, 4 PROFILE_WAS_BLOCKED, 5 MY_PROFILE_WAS_BLOCKED, 6 FRIEND_LIMIT_REACHED, 7 TARGET_FRIEND_LIMIT_REACHED, 8 TARGET_FRIEND_REQUESTS_DISALLOWED, 9 FRIEND_REQUEST_LIMIT_REACHED |
| `profile/friend/request/remove/{id}` | `RemoveFriendRequestResponse {code, friend_status}` — 2 REQUEST_REMOVED, 3 FRIENDSHIP_REMOVED |
| `profile/friend/request/hide/{id}` | `Response` (hides a recommendation/request entry) |

`friend_status` in these responses is the enum string as in 2.2.

### 2.5 Block list (`ProfileBlockListApi`) — all GET

- `profile/blocklist/add/{id}?token=` → `BlockProfileListAddResponse` (2 ALREADY_IN_BLOCKLIST, 0 added)
- `profile/blocklist/remove/{id}?token=` → `Response`
- `profile/blocklist/all/{page}?token=` → `PageableResponse<Profile>` (page 0-based; requires token)

### 2.6 Badges (`ProfileBadgeApi`) — token required

- `GET profile/{id}/badge/list?recent=<str>&token=` → `ProfileBadgeSectionsResponse {code, profile, recent:[Badge], sections:[BadgeSection], showcased:[Badge], total_count}`
- `GET profile/{id}/badge/list/{categoryId}/{page}?token=` → `ProfileBadgePageableResponse<Badge> {code, content, total_count, total_page_count, current_page, profile}`
- `GET profile/preference/badge/edit/{id}?token=` → `ProfileBadgeResponse {code, badge}` (set displayed badge)
- `GET profile/preference/badge/remove?token=` → `Response`
- `POST profile/preference/badge/showcase/pin/{id}?token=` → `ProfileBadgeShowcaseResponse` (2 INVALID_BADGE, 3 LIMIT_REACHED)
- `POST profile/preference/badge/showcase/unpin/{id}?token=` → `ProfileBadgeShowcaseResponse`
- `POST profile/preference/badge/showcase/reorder?token=` body `{"ids":[<long>,...]}` → `ProfileBadgeShowcaseResponse`

`Badge` key JSON: `id`, `name`, `description`, `rarity`, `type` (0 static, 1 animation), `timestamp`, `category` (`{id,title,...}`), `image_url`, `image_medium_url`, `image_small_url`, `badgeUrl`? (public field `badgeUrl` serialized as `badgeUrl`), `is_available`, `is_owned`, `is_selected`, `is_showcased`, `ownership_percentage`, `award`.

### 2.7 Profile health (`ProfileHealthApi`) — token required

- `GET profile/health/status?token=` → `ProfileHealthStatusResponse {code, ban_count, ban_for_3_month_count, blog_mute_expires, blog_suspension_expires, last_ban_expires, last_ban_timestamp}`
- `GET profile/health/enforcement/account/all/{page}?token=` → raw JSON **array** `[ProfileEnforcement]` (not wrapped in `{code}`)
- `GET profile/health/enforcement/content/all/{page}?token=` → raw JSON array `[ProfileEnforcement]`
- `GET profile/health/enforcement/{id}?token=` → `ProfileEnforcementResponse {code, enforcement}`
- `POST profile/health/enforcement/{id}/appeal?token=` body `{"message":"..."}` → `ProfileEnforcementAppealResponse` (`{code}`)

### 2.8 Account deletion (`ProfileDeletionApi`) — token required

- `GET profile/deletion/status?token=` → `ProfileDeletionResponse {code, requested_at, delete_at}`
- `POST profile/deletion/request?token=` **form** `password` → `ProfileDeletionResponse`
- `POST profile/deletion/cancel?token=` no body → `ProfileDeletionResponse`
- Codes: `2` ALREADY_REQUESTED, `3` NOT_FOUND, `4` ALREADY_PROCESSED, `5` IN_PROGRESS, `6` INVALID_PASSWORD, `7` UNKNOWN_ERROR; `0` success with `requested_at`/`delete_at` (Unix seconds).

### 2.9 Other profile endpoints

- `GET profile/vote/release/unvoted/{page}?token=`, `GET /profile/vote/release/voted/{p_id}/{page}?sort=&token=`, `GET /profile/vote/release/unvoted/last?token=` → `PageableResponse<Release>` (`ProfileReleaseVoteApi`).
- `GET role/all/{page}/{role_id}?token=` → `PageableResponse<ProfileRole>`.
- `POST profile/process/{id}?token=` body `{"banReason": string|null, "banExpires": long|null, "is_banned": bool}` (moderator).

---

## 3. Lists / Bookmarks

### 3.1 Status constants (`ProfileList`, also `ProfileStatusNotificationPreference.Status`)

| Value | Meaning | Tabs |
|---|---|---|
| 0 | not in any list (sentinel/clear) | — (also `FAVORITE_STATUS` only in notification prefs) |
| 1 | Watching | `INNER_TAB_*_WATCHING` |
| 2 | Planned / Plans | `INNER_TAB_*_PLANS` |
| 3 | Completed | `INNER_TAB_*_COMPLETED` |
| 4 | On hold | `INNER_TAB_*_HOLD_ON` |
| 5 | Dropped | `INNER_TAB_*_DROPPED` |

Favorites is a separate list (`favorite/*`), **not** a profile-list status.

### 3.2 Sort & filter values (`sort`, `filter_announce`)

Sort (used by `favorite/all`, `profile/list/all/...`, `profile/vote/...`; persisted per tab):
| sort | Meaning (RU label) |
|---|---|
| 1 | date added, newest first (default; «По добавлению / От новых к старым») |
| 2 | date added, oldest first |
| 3 | release year/date desc («По году / От новых к старым») |
| 4 | release year/date asc |
| 5 | title A→Я («По алфавиту / От А до Я») |
| 6 | title Я→А |
| 7 | rating desc («По рейтингу / По убыванию») |
| 8 | rating asc |

Verified live on `profile/list/all/106/2/0`; always send an explicit `sort` (server default when omitted differs from sort=1).

`filter_announce`: **0 = all (no filter), 1 = only announced releases, 2 = without announced releases** (verified live: 1 returned 0 on a list without announcements). UI exposes the filter menu only on Favorites and Plans tabs (bookmarks and profile lists).

### 3.3 Bookmarks screen (`BookmarkTabsFragment` → `BookmarksTabFragment`)

Top-level tabs are a ViewPager2 with **8 fixed pages** (index → inner key → title):

| Idx | Inner key | Title | Endpoint (token required) | Extra query | Defaults |
|---|---|---|---|---|---|
| 0 | `INNER_TAB_BOOKMARKS_COLLECTIONS` | Коллекции | `GET collectionFavorite/all/{page}` → `PageableResponse<Collection>` | — | page 0 |
| 1 | `INNER_TAB_BOOKMARKS_HISTORY` | История | `GET history/{page}` → `PageableResponse<Release>` | — | page 0 |
| 2 | `INNER_TAB_BOOKMARKS_FAVORITES` | Избранное | `GET favorite/all/{page}` → `PageableResponse<Release>` | `sort`, `filter_announce` | sort 1, filter 0 |
| 3 | `INNER_TAB_BOOKMARKS_WATCHING` | Смотрю | `GET profile/list/all/1/{page}` → `PageableResponse<Release>` | `sort`, `filter_announce` | sort 1, filter 0 |
| 4 | `INNER_TAB_BOOKMARKS_PLANS` | В планах | `GET profile/list/all/2/{page}` | `sort`, `filter_announce` | sort 1, filter 0 |
| 5 | `INNER_TAB_BOOKMARKS_COMPLETED` | Просмотрено | `GET profile/list/all/3/{page}` | `sort`, `filter_announce` | sort 1, filter 0 |
| 6 | `INNER_TAB_BOOKMARKS_HOLD_ON` | Отложено | `GET profile/list/all/4/{page}` | `sort`, `filter_announce` | sort 1, filter 0 |
| 7 | `INNER_TAB_BOOKMARKS_DROPPED` | Брошено | `GET profile/list/all/5/{page}` | `sort`, `filter_announce` | sort 1, filter 0 |

- Default selected page: pref `BOOKMARKS_DEFAULT_PAGE` (values 0..7, default **2 = Favorites**).
- Sort enabled on tabs 2–7 (not Collections/History); each tab stores its own sort in prefs (see 3.7), default 1.
- Each `BookmarksTabFragment` is keyed by `SELECTED_INNER_TAB_VALUE`; refresh events re-fetch; pull-to-refresh resets page to 0.
- `collectionFavorite/*` uses **camelCase** path segment; add/delete: `GET collectionFavorite/add/{collectionId}?token=`, `GET collectionFavorite/delete/{collectionId}?token=` (responses code-only DTOs).

### 3.4 Profile lists screen (`ProfileListsFragment` → 5 tabs)

Owned by a profile (arg `PROFILE_ID`). Tabs: 0 Watching, 1 Plans, 2 Completed, 3 Hold On, 4 Dropped (`INNER_TAB_PROFILE_LIST_WATCHING/PLANS/COMPLETED/HOLD_ON/DROPPED`). Every tab calls:
`GET profile/list/all/{profileId}/{status}/{page}?sort={sort}&filter_announce={fa}&token=` → `PageableResponse<Release>` (page 0-based; sort default 1; filter default 0; sort pref shared with bookmarks tab of same status). Works anonymously without token (verified live). For own lists bookmarks screen uses the shorter `profile/list/all/{status}/{page}` form.

### 3.5 Mutations (`ProfileListApi`, `FavoriteApi`, `HistoryApi`)

| Action | Request | Response |
|---|---|---|
| Add/move release to profile list status | `GET profile/list/add/{status}/{r_id}?token=` (status 1..5) | `ProfileListResponse {code}` — server moves it from previous status; client updates counts and sets `profile_list_status=status` on success |
| Remove from profile list | `GET profile/list/delete/{status}/{r_id}?token=` (pass current status) | `ProfileListResponse {code}` |
| Favorite add | `GET favorite/add/{r_id}?token=` | `FavoritesResponse {code}`: 2 RELEASE_NOT_FOUND, 3 RELEASE_ALREADY_IN_FAVORITE |
| Favorite remove | `GET favorite/delete/{r_id}?token=` | `FavoritesResponse {code}` |
| History add | `GET history/add/{r_id}/{s_id}/{position}?token=` (`r_id` release, `s_id` source, `position` episode) | `HistoryResponse {code}` |
| History delete | `GET history/delete/{r_id}?token=` | `HistoryResponse {code}` |
| Collection favorite add/remove | `GET collectionFavorite/add/{id}?token=`, `GET collectionFavorite/delete/{id}?token=` | `FavoriteCollectionAddResponse` / `FavoriteCollectionDeleteResponse` (`{code}`) |

- Switching status: `add(newStatus, releaseId)` directly (if `newStatus == 0` client calls `delete(oldStatus, releaseId)`). Server performs the move; success is `code == 0`.
- On success the client emits an event; bookmark tabs update/patch counts and re-sort/re-fetch. List item `Release` has `profile_list_status` (int), `is_favorite` (bool), `is_viewed` (bool), `my_vote`/`your_vote` (int), `status_id`, `status` object, `title_ru`, `title_original`, `image`, `year`, `rating`, `grade`, `episodes_total`, `episodes_released`, `is_release_type_notifications_enabled`, `profile_release_type_notification_preference_count`, etc. Note: on **other users'** lists live server returned `profile_list_status: null`; don't rely on it from list responses (track local state).
- `Release` key JSON: `id`, `title_ru`, `title_original`, `title_alt`, `image` (full URL), `poster` (hash), `year` (string), `status` `{id,name}`, `status_id`, `profile_list_status`, `is_favorite`, `is_viewed`, `my_vote`, `your_vote`, `rating` (int), `grade` (double), `episodes_total`, `episodes_released`, `is_announce` is not present; `is_adult`, `is_deleted`, `is_view_blocked`, `is_play_disabled`, `is_tpp_disabled`, `can_video_appeal`, `can_torlook_search`, `age_rating`, `last_view_timestamp`, `last_view_episode`, `last_view_episode_name`, `last_view_episode_type_name`, `profile_release_type_notification_preferences`, counts (`favorites_count`, `watching_count`, `plan_count`, `completed_count`, `hold_on_count`, `dropped_count`, `comment_count`, `collection_count`, `badge_count`, `related_count`), `screenshot_images`, `related_releases`, `recommended_releases`, `episode_last_update`, `video_banners`, `comments` (sometimes), `note*` colors.

### 3.6 Pagination & refresh behavior

- State starts page `0`; load page 0; append `content`; increment local page. `loadMore` when last page yielded 25 items (client guard `size >= 25`) and `current_page < total_page_count`. Server page size = 25 (verified: 25/25/25/24 for 99 items).
- Pull-to-refresh resets page 0 and clears accumulated list; tab switch uses cached flag (`lI1lII1Ill1`) or loads when fragment recreated.
- Empty-state text depends on tab; Collections/History have no sort.

### 3.7 Local prefs (SharedPreferences) for lists

- `BOOKMARKS_DEFAULT_PAGE` int default `2`.
- Per-tab sort keys (int, default `1`): `BOOKMARKS_FAVORITES_SORT`, `BOOKMARKS_WATCHING_SORT`, `BOOKMARKS_PLANS_SORT`, `BOOKMARKS_COMPLETED_SORT`, `BOOKMARKS_HOLD_ON_SORT`, `BOOKMARKS_DROPPED_SORT`. Profile-lists tabs share these same keys by status.
- Favorite/filter selection is not persisted (`filterAnnounce` starts 0 each session).

---

## 4. Settings / Preferences

### 4.1 `ProfilePreferenceResponse` JSON (`GET profile/preference/my`)

```
code
avatar, status, vk_page, tg_page          (strings, "" default)
badge                                     (Badge|null)
available_themes: [{id, name}]
selected_theme_id                         (long)
pinned_section_id                         (int|null)
privacy_counts, privacy_social, privacy_stats   (int 0..2)
privacy_friend_requests                   (int 0..1)
episode_channel_widgets_hidden            (bool)
is_incognito                              (bool)
is_vk_bound, is_google_bound, is_telegram_bound, is_yandex_bound (bool)
is_login_changed                          (bool)
is_change_login_banned, ban_change_login_expires   (bool, long)
is_change_avatar_banned, ban_change_avatar_expires (bool, long)
email_hint, channel_id                    (string|null, long|null)
```
No `sponsorship_expires` here (that's `profile/info`).

### 4.2 Notification preferences (`NotificationPreferenceApi`) — all `?token=`

`GET profile/preference/notification/my` → `NotificationPreferenceResponse`:
- `is_article_notifications_enabled`, `is_comment_notifications_enabled`, `is_episode_notifications_enabled`, `is_first_episode_notification_enabled`, `is_my_article_comment_notifications_enabled`, `is_my_collection_comment_notifications_enabled`, `is_related_release_notifications_enabled`, `is_release_type_notifications_enabled`, `is_report_process_notifications_enabled` (all bool, snake_case keys).
- `profileStatusNotificationPreferences`: array of `{"status": "<enum name>"}` where names are `FAVORITE_STATUS` (0), `STATUS_WATCHING` (1), `STATUS_PLAN` (2), `STATUS_COMPLETED` (3), `STATUS_HOLD_ON` (4), `STATUS_DROPPED` (5).
- `profileTypeNotificationPreferences`: array of `{"type": <Type object>}` (episode type: `id`, `name`, `icon`, `is_sub`, `workers`, `episodes_count`, `view_count`, `pinned`, `quality`).

Toggle endpoints — **GET, no body; each flips the current value server-side**, response `Response {code}`:
`profile/preference/notification/article/edit`, `comment/edit`, `episode/edit`, `episode/first/edit`, `my/article/comment/edit`, `my/collection/comment/edit`, `related/release/edit`, `report/process/edit`, `selected/releases/edit`.

Release-type prefs:
- `GET profile/preference/notification/release/all/{page}?token=` → `PageableResponse<Release>` (releases with per-type prefs).
- `GET profile/preference/notification/release/type/{releaseId}?token=` → `ProfileReleaseTypeNotificationPreferencesResponse {code, profile_release_type_notification_preferences:[{type: Type}]}`.
- `POST profile/preference/notification/release/type/edit?token=` body `{"release_id": <long>, "profile_release_type_notification_preferences":[<typeId long>,...]}` → `Response`.
- `POST profile/preference/notification/type/edit?token=` body `{"profileTypeNotificationPreferences":[<typeId long>,...]}` (global per-type) → `Response`.
- `POST profile/preference/notification/status/edit?token=` body `{"profileStatusNotificationPreferences":[<int 0..5>,...]}` → `Response`.

### 4.3 Theme / settings models

- `Theme` JSON (inside `ProfileSelectThemeResponse.theme`): `id`, `name`, `theme_enabled`, `theme_gradient_start_color`, `theme_gradient_end_color`, `theme_gradient_angle`, `theme_icon_res_name`, `theme_icon_url`, `theme_icon_color`, `theme_icon_alpha`, `theme_icon_density`, `theme_icon_size`, `theme_animation_enabled`, `theme_animation_speed`, `theme_background_url`, `theme_background_mode`, `theme_background_alpha`. Constants: `AUTO_THEME = 1`, `NO_THEME_ID = 2`.
- `ProfileInfoResponse` (`profile/info`, polled on main): see 2.1; stores `CHANNEL_ID`, `PRIVILEGE_LEVEL_ID`, `RATING_SCORE`, `SPONSORSHIP_EXPIRES`, `IS_SPONSOR`; code 402/403 → banned screens.
- Notification/logout/other screens have no extra API beyond above (logout is local: clear token + set guest).

---

## 5. JSON key reference (required response types)

| Type | Keys (JSON spelling) |
|---|---|
| `Response` | `code` |
| `PageableResponse<T>` | `code`, `content`, `total_count`, `total_page_count`, `current_page` |
| `ProfileToken` | `id`, `token` |
| `SignInResponse` | `code`, `profile`, `profileToken` |
| `SignUpResponse` | `code`, `hash`, `code_length`, `code_time_left`, `codeTimestampExpires`, `suggested_logins` |
| `VerifyResponse` | `code`, `profile`, `profileToken`, `suggested_logins` |
| `CheckLoginResponse` | `code`, `available`, `suggested_logins` |
| `RestoreResponse` | `code`, `hash`, `code_length`, `code_time_left`, `codeTimestampExpires` |
| `RestoreResendResponse` / `ResendResponse` | `code`, `code_length`, `code_time_left`, `timestampExpires` |
| `RestoreVerifyResponse` | `code`, `profile`, `profileToken`, `attempts_left` |
| `ProfileResponse` | `code`, `profile`, `is_my_profile` |
| `ProfileInfoResponse` | `code`, `ban_expires`, `channel_id`, `is_banned`, `is_perm_banned`, `is_sponsor`, `privilege_level`, `rating_score`, `sponsorship_expires` |
| `Profile` | key fields in 2.2 (all snake_case except `sponsorshipExpires`) |
| `ProfileSocialResponse` | `code`, `vk_page`, `tg_page`, `inst_page`, `tt_page`, `discord_page` |
| `ProfileListResponse` | `code` only |
| `FavoritesResponse` | `code` only (codes 2,3) |
| `HistoryResponse` | `code` only |
| `ProfilePreferenceResponse` | keys listed in 4.1 |
| `ProfileSelectThemeResponse` | `code`, `theme` |
| `QrAuthResponse` | `code`, `status`, `key`, `secret`, `pin`, `device`, `country_code`, `expires_in`, `poll_interval`, `attempts_left`, `profile`, `profileToken` |
| `SocialEditResponse` | `code` (codes 2..6) |
| `ChangeLoginInfoResponse` | `code`, `is_change_available`, `last_change_at`, `next_change_available_at`, `login`, `avatar` |
| `ChangeLoginResponse` | `code`, `suggested_logins` |
| `ChangePasswordResponse` | `code`, `token` |
| `ChangeEmailResponse` | `code`, `hash`, `timestamp_expires` |
| `ChangeEmailResendResponse` | `code`, `timestamp_expires` |
| `ProfileDeletionResponse` | `code`, `requested_at`, `delete_at` |
| `SendFriendRequestResponse` / `RemoveFriendRequestResponse` | `code`, `friend_status` |
| `ProfileHealthStatusResponse` | `code`, `ban_count`, `ban_for_3_month_count`, `blog_mute_expires`, `blog_suspension_expires`, `last_ban_expires`, `last_ban_timestamp` |

Only these are camelCase where snake would be expected: **`profileToken`**, **`codeTimestampExpires`**, **`timestampExpires`** (auth responses), **`sponsorshipExpires`** (inside `Profile`), **social-edit request keys** (`vkPage`, `tgPage`, `instPage`, `ttPage`, `discordPage`), `ProfileProcessRequest` (`banReason`, `banExpires`, `is_banned`), `SelectPinnedSectionRequest.id`, `SelectThemeRequest.id`, `ReorderBadgeShowcaseRequest.ids`, `PrivacyEditRequest.permission`, `ProfileStatusNotificationPreferencesEditRequest.profileStatusNotificationPreferences`, `ProfileTypeNotificationPreferencesEditRequest.profileTypeNotificationPreferences`. Everything else listed above is snake_case.

---

## 6. Live-verified observations (caveats)

1. `GET profile/1?token=` (anonymous) returns `{"code":0,"profile":{...},"is_my_profile":false}`; extra server keys not in DTO must be ignored. `sponsorshipExpires` really is camelCase inside `profile`.
2. `GET profile/list/all/106/2/0?token=` works anonymously; 99 items → `total_count:99, total_page_count:3` (last page index), page 0/1/2 return 25/25/25, page 3 returns 24. Items on someone else's list had `profile_list_status:null`, `is_favorite:false`.
3. Sort/filter live check: `sort=1..8` and `filter_announce=0/1/2` behave as tabled in 3.2; omitting `sort` gives a different order than `sort=1`, so always pass it.
4. `GET profile/social/{id}?token=` returns `{"code":401}` anonymously; `profile/list/all/{status}/{page}`, `favorite/all/{page}`, `history/{page}`, `profile/info`, `profile/preference/*` all require token.
5. `auth/signIn` invalid → `{"code":2,"profile":null,"profileToken":null}`; `auth/checkLogin` taken → `{"code":0,"available":false,"suggested_logins":[...]}` (code 0 even when unavailable!); invalid/short → `{"code":2,"available":false}`.
6. `auth/qr/create` → `{"code":0,"key":"...","secret":"...","pin":"9579","expires_in":600,"poll_interval":3}`; polling status with no token needed → `{"code":0,"status":0}`. `auth/qr/open` requires token (401 anonymously).
7. `auth/restore` nonexistent → `{"code":2,"hash":"","codeTimestampExpires":0}`; `auth/restore/resend` nonexistent → `{"code":2,"timestampExpires":0}`.
8. All observed error responses were HTTP 200; inspect `code`.
9. `collectionFavorite/all/{page}` (camelCase path) is the Collections tab; profile lists are 5 status tabs separate from bookmarks' top-level tabs (Collections, History, Favorites, Watching, Plans, Completed, Hold On, Dropped — default Favorites index 2).
10. Passwords: never hashed client-side; 6–32 chars for sign-up/new password, sign-in form only enforces non-empty & ≤32; login 3–20 chars.

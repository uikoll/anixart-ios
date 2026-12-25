# Anixart (Android v11.2) — UI/UX Inventory for SwiftUI Reimplementation

Compiled from apktool-decoded resources (`tools/apktool_out/res`, real resource names) and JADX sources
(`anixart-jadx/sources/com/swiftsoft/anixartd`). Russian strings are taken verbatim from `res/values/strings.xml` (UTF-8).
Layouts with real names exist for almost every screen, so each screen below maps to a concrete Android layout/fragment.

---

## 1. App identity & entry points

| Item | Value |
|---|---|
| App name | **Anixart** (`app_name`) |
| Package | `com.swiftsoft.anixartd` |
| Version | `versionName 11.2`, `versionCode 26122510` (Start shows `Версия 11.2`; settings footer `Версия 11.2 Сборка 26122510`) |
| SDK | minSdk 24, targetSdk 37, compileSdk 37 (Material3 / Material3 Expressive, DayNight) |
| Application | `com.swiftsoft.anixartd.App`, theme `@style/AppTheme`, icon `@mipmap/ic_launcher`, roundIcon same, banner `@mipmap/ic_banner`, `usesCleartextTraffic=true`, network security config trusts system + `@raw/isrgrootx1` |
| App icon switching | Launcher alias `AppIconDefault` (enabled, `ic_launcher`); disabled aliases `AppIconClassic` (`ic_launcher_classic`), `AppIconDream` (`ic_launcher_dream`), `AppIconRime` (`ic_launcher_rime`), all targeting `StartActivity` |
| Backend | `https://api-s.anixsekai.com/` (per brief) |

### Activities (app-owned, in manifest order)

| Activity | Notes |
|---|---|
| `ui.activity.StartActivity` | Exported; theme `AppTheme.Start` (`windowBackground=@drawable/splash`). Handles launcher, `GET_CONTENT file/*`, and all deep links. Cold-start screen then routes to `MainActivity`, `AuthActivity`, or `UpdateActivity`. |
| `ui.activity.UpdateActivity` | Forced/optional update screen. |
| `ui.activity.TelegramAuthActivity` | Telegram auth bridge. |
| `ui.activity.AuthActivity` | Exported, `singleTask`, theme `AppTheme.Auth`; hosts sign-in / sign-up / restore / verify / QR flows; deep link for Telegram login callback. |
| `ui.activity.MainActivity` | Exported, single-activity shell; `FragNavController` (custom FragNav lib) with 5 root tabs + stacked fragments; `windowSoftInputMode=stateAlwaysHidden|adjustPan`. |
| `ui.activity.webplayer.WebPlayerActivity` | WebView player for source embeds. |
| `ui.activity.swiftplayer.SwiftPlayerActivity` | Built-in Media3 player; `supportsPictureInPicture=true`, `resizeableActivity=true`, theme `AppTheme.SwiftPlayer` (dark `#121212`). |
| `ui.activity.swiftplayer.legacy.SwiftPlayerLegacyActivity` | Legacy built-in player (`AppTheme.SwiftPlayerLegacy`). |
| `ui.activity.embed.EmbedActivity` | PiP/embed player container (`AppTheme.SwiftPlayer`). |
| `ui.activity.kodik.KodikAdActivity`, `ui.activity.ad.TvAdActivity` | Ad / Kodik ad activities (black theme). |
| `com.canhub.cropper.CropImageActivity` | Avatar/cover crop (`AppTheme.CropImage`). |

### Deep links

**`StartActivity`**
- `https` + `http`, hosts (all with same pathPrefix list): `anixart-app.com`, `mirror.anixart-app.com`, `anixartapp.com`, `mirror.anixartapp.com`, `anixart.app`, `mirror.anixart.app`, `anixart.tv`, `mirror.anixart.tv`, `beta.anixart.tv` (`autoVerify=true`).
- `pathPrefix`: `/release`, `/collection`, `/profile`, `/channel`, `/article`, `/filter`, `/achievement`, `/sign-in/qr`, `/app-icon`.
- Custom scheme: `anixart://` (no host/path filter).
- `DeepLinkUtils` accepts host in {`anixart.tv`, `anixart.app`, `anixartapp.com`, `anixart-app.com`} and auto-adds `mirror.` variants; QR `/sign-in/qr` stores `PendingQrSignIn` for `AuthActivity`; `/filter` passes `FILTER_URL_VALUE`; `/achievement` passes `ACHIEVEMENT_CLAIM_CODE_VALUE`; `/app-icon` switches launcher icon.

**`AuthActivity`**
- `https://app1593901251-login.tg.dev/tglogin` (host = `@string/telegram_redirect_host`, `pathPrefix=/tglogin`, `autoVerify`). This is the Telegram auth callback.

### MainActivity structure (`layout/activity_main.xml`)

```
RelativeLayout
├─ BlurTarget (blurTarget) → CoordinatorLayout (container) → FrameLayout (root_container)   ← fragment container
├─ NavigationRail (navigationRail, visibility=gone by default; tablets/TV/D-pad)
│    menu=@menu/navigation_rail_menu (Главная, Закладки, Обзор, Лента), headerLayout=@layout/navigation_rail_search
└─ BottomBarLayout (bottomContainer)
     ├─ FloatingTabBar (navigation) menu=@menu/bottom: 4 tabs + action group (Поиск)
     ├─ RelativeLayout (mAdViewLayout, 50dp): TextView "Реклама" + Yandex BannerAdView
     ├─ UpdateBannerView (updateBanner, gone)
     └─ BlurView (bottomBlur) — glass backdrop behind floating tab bar
```

`FragNavController` roots (indices 0..4): `HomeFragment`, `DiscoverFragment`, `BookmarkTabsFragment`, `FeedFragment`, `NeedAuthFragment` (for auth-only tabs).
State keys: `TAB_HOME`, `TAB_DISCOVER`, `TAB_BOOKMARKS`, `TAB_FEED`.
Tab content (`fragment_tab.xml`, `fragment_tabs.xml`, `fragment_bookmark_tabs.xml`, `fragment_feed_tabs.xml`):
`CoordinatorLayout` → `ViewPager2` + `AppBarLayout` (`Toolbar` with `include_main_header` + `FloatingTabsBar`/`FloatingTabLayout`) and inside each tab `SwipeRefreshLayout` → `EpoxyRecyclerView` + `ProgressBar` + `error` include. No XML for content items (built with Epoxy controllers); item layouts are real XML (see §4).

---

## 2. Theme

Source: `res/values/colors.xml`, `res/values-night/colors.xml`, `res/values/styles.xml`, `res/values-night/styles.xml`, `res/values-night-v29/v31`, `res/values-v31/colors.xml` (dynamic colors exist only for Material lib defaults; app theme disables elevation overlay).

### 2.1 Semantic color tokens (base app theme `BaseTheme`, parent `Theme.Material3.DayNight.NoActionBar`)

| Token (attr / color) | Light | Night (Тёмная тема) | Deep black (Глубокий чёрный) |
|---|---|---|---|
| Screen background (`screen_background`, `windowBackground`) | `#FFFFFF` | `#121212` | `#000000` |
| Surface / primary (`colorSurface`) | `#FFFFFF` | `#121212` | `#000000` |
| Secondary background (`backgroundColorSecondary`, cards/dialogs/sheets/nav bar) | `#FEFFFF` | `#252525` | `#1C1C1C` (`deep_black_surface`) |
| Tertiary background (`backgroundColorTertiary`) | `#F5F5F5` | `#1A1A1A` | `#121212` (`deep_black_surface_low`) |
| Search bar alt / placeholder (`search_bar_alt`) | `#F5F5F5` | `#252525` | `#1C1C1C`/`#252525` |
| **Accent / primary** (`colorAccent`, `colorPrimary`, `carmine`) | **`#F04E5C`** | `#E0E0E0` | `#E0E0E0` |
| Accent tint for icons/topic labels (`iconAccentTintColor`) | `#F04E5C` | `#E8DEF8` (lavender) | `#E8DEF8` |
| Accent alpha 10 / 20 / 70 | `#1AF04E5C` / `#33F04E5C` / `#B3F04E5C` | `#1AE0E0E0` / `#33E0E0E0` / `#B3E0E0E0` | same as night |
| Text primary (`primaryTextColor`) | `#212121` | `#E0E0E0` | `#E0E0E0` |
| Text secondary (`secondaryTextColor`) | `#757575` | `#9E9E9E` | `#9E9E9E` |
| Text tertiary (`tertiaryTextColor`) | `#9E9E9E` | `#757575` | `#757575` |
| Text quaternary (`quaternaryTextColor`) | `#BDBDBD` | `#424242` | `#424242` |
| Separator (`separatorColor`) | `#1A000000` | `#1AFFFFFF` | `#1AFFFFFF` |
| Icon tint (`iconTintColor`) | `#757575` | `#757575` | `#757575` |
| Icon alt (`iconAltTintColor`) | `#F04E5C` | `#E0E0E0` | `#E0E0E0` |
| Icon secondary (`iconSecondaryTintColor`) | `#E0E0E0` | `#616161` | `#616161` |
| Link (`link_color`) | `#F04E6C` | `#428BF0` | `#428BF0` |
| Error (Material3 default, no custom override) | `#B3261E` | `#F2B8B5` | `#F2B8B5` |
| Destructive / red (`red`, `preference_danger`) | `#FF605B` | `#C24F4E` / `#F2B8B5` | `#F2B8B5` |
| Danger dialog background (`dialog_danger_background`) | `#FFE9E9` | `#3A1B1B` | `#3A1B1B` |
| FAB container (`fab_background`) | `#FFDAD7` | `#494458` | `#494458` |
| Progress tint / track | `#F04E5C` / `#E0E0E0` | `#E0E0E0` / `#424242` | same |
| Skeleton shimmer base / highlight | `#E1E1E1` / `#F0F0F0` | `#2C2C2C` / `#3A3A3A` | same |
| Image placeholder / shimmer | `#F5F5F5` / `#EEEEEE` | `#252525` / `#2E2E2E` | same |
| Status bar | `windowLightStatusBar=true`, night uses `statusBarColor=?screenBackgroundColor` | icons light | icons light |

Extra palette colors (base / night):
`green #73C978 / #70A873`, `blue #6979CE / #6974AD`, `yellow #FFD468 / #DB9D39`, `purple #C373C9 / #A770AC`, `red #FF605B / #C24F4E`, `lavender #E8DEF8` (used as accent in night), `yellow_primary #FF9800`, `green_primary #4CAF50`, `blue_primary #2196F3`, `shortcake #F26464`.
Preference icons: `preference_icon = carmine / lavender`, `preference_icon_container = #FDE4E6 / #4A4458`, `preference_screen_background = #F2F2F2 / #121212`, `preference_segment_background = #FFFFFF / #252525`.

### 2.2 Bottom navigation colors

| Token | Light | Night |
|---|---|---|
| `bottom_nav_background` | `#FFFFFF` | `#252525` |
| `bottom_nav_background_alpha` (blur/scrim) | `#E6FFFFFF` | `#E6252525` |
| `bottom_bar_backdrop_alpha` | `#E6FFFFFF` | `#E6121212` |
| `bottom_nav_indicator_icon` (inactive) | `#757575` | `#9E9E9E` |
| `bottom_nav_indicator_icon_checked` | `#F04E6C` | `#E8DEF7` |
| `bottom_nav_indicator_label` / `_checked` | `#757575` / `#F04E6C` | `#9E9E9E` / `#E8DEF7` |
| `bottom_nav_indicator_active` (pill behind active tab) | `#FFDAD7` | `#494458` |
| `floating_tabs_shadow_key` / `floating_tab_bar_shadow_key` | `#1C000000` / `#38000000` | `#2A000000` / `#54000000` |

### 2.3 Domain colors

**Release status chips** (`release_status_*`, text `#FFFFFF`):
watching `#2E7D32` (night `#2D6E35`), completed `#4255C0` (`#3E4D9E`), dropped `#C62828` (`#A83434`), hold_on `#FFC93C` text `#3A2A00` (`#E0A93A` / `#2B1F00`), plan `#8E3B9A` (`#7E3E88`).

**Release tile tints** (used in list-tile badges; light fill/icon/label → night):
accent `#33F04E5C` / `#F04E5C` / `#C83A47`; list (blue) `#336979CE` / `#4A5AB0` / `#3B4999`; green `#3373C978` / `#3B8F42` / `#2F7535`; purple `#33C373C9` / `#9A4AA0` / `#7E3784`; red `#2EFF605B` / `#C7352F` / `#A82B26`; yellow/favorite `#57FFD468` / `#9A6F00` / `#765500`; plain outline `release_tile_icon #616161`.
Watch strip: `release_watch_strip #1AF04E5C`, progress `#33F04E5C`, text `#C83A47` (night `#1AE0E0E0`, `#33E0E0E0`, `#D6D6D6`).

**Badge rarities**: common `#6B6B6B`, uncommon `#27734B`, rare `#3869B1`, epic `#8549AC`, legendary `#8B621D` (night: `#AAAAAA`, `#84C89E`, `#91B9F8`, `#C69AE8`, `#E6BB6E`); badge tile `#EDEDED` / `#38373A` selected / night `#252525` / `#38373A`; selection = carmine / lavender; favorite burst `#FFB300` / `#F2C46D`; collection favorite text uses yellow label.

**Collection cover palettes** (fill / mark, light → night): ruby `#FBE4E7`/`#C2414F` → `#4D2229`/`#E07A87`; amber `#FBEFD9`/`#B7832A` → `#4A3A1E`/`#D9A84E`; peridot `#EEF3DD`/`#6F8F2C` → `#33401F`/`#A8C66C`; turquoise `#DFF2F1`/`#278B88` → `#1F4245`/`#6CC7C4`; tanzanite `#E6EAF8`/`#5163BE` → `#2B3354`/`#8C9BE0`; amethyst `#EDE7F6`/`#7E57C2` → `#3A2F52`/`#A08ED6`; kunzite `#F8E6F1`/`#AD4F88` → `#4A2D44`/`#D08DBE`. Channel avatar gradients (`channel_avatar_*` top/bottom/mark) exist for the same 7 names.

**Quality badges** (download/quality labels): SD `#EFEFEF`/`#666666` (night `#2C2C2C`/`#ADADAD`), FHD/QHD `#EEF0F8`/`#53689D` (`#292C39`/`#A5B1DA`), UHD `#F8EEDB`/`#925D06` (`#342D21`/`#DDB66A`).

**Notification type colors**: release `#FF9800`, episode `#2196F3`, comment `#4CAF50`, friend `#9C27B0`, article `#FF6B35`.

**Player palette** (`AppTheme.SwiftPlayer` / `AppTheme.SwiftPlayerLegacy`): background/status bar `#121212`, nav bar `#000000`, surface `#1C1B1F`, surfaceBright `#3B3B3B`, surfaceContainerHighest `#313033`, accent/primary `#E0E0E0`, onBackground `#121212`, icon accent lavender, `player_accent #F04E5C`, `player_button #A33A3236`, `player_capsule #E6FFFFFF`, `player_play_button #D9FFFFFF`, `player_ink #1D181B`, `player_sheet #211E20`, `player_sheet_row #14FFFFFF`, `player_sheet_text_secondary #BDFFFFFF`, `player_text_secondary #D1FFFFFF`. Player strings are localized for TV/remote too.

**Other**: `app_toast_icon carmine/lavender`, `app_toast_icon_container #24F04E5C / #29E8DEF8`, `tooltip_background #F26464 / #494458`, `refresh_progress #F04E6C / #E0E0E0`, `swipe_action_delete = red`, `swipe_action_pin = blue`, `search_bar_alt`, social brand colors (VK `#0077FF`, Telegram `#0088CC`, Discord `#5865F2`, Instagram `#E1306C`), `qr_sign_in_pin_stroke #33000000 / #4DFFFFFF`.

### 2.4 Typography

Fonts live in `res/font/` (no fonts in `assets/`):

| File | Family | Usage (layout references) |
|---|---|---|
| `res/font/roboto_medium.ttf` | Roboto Medium | Dominant UI font (233 layout refs; buttons, titles, list items) |
| `res/font/roboto_black.ttf` | Roboto Black | 3 refs: `item_episode_type_name`, `item_episode_type_with_channel`, `item_downloads_source` (group headers in Episodes/Downloads) |
| `res/font/roboto_medium_numbers.ttf` | Roboto Medium numerals | Numeric counters |
| `res/font/proxima_nova_bold.otf` | Proxima Nova Bold | Bundled; no `@font/` refs in layouts/styles (available for branding) |
| `res/font/product_sans_medium.ttf` (+ `product_sans.xml`) | Product Sans Medium | Accent/branding text |
| `res/font/ytsans_medium.otf` | YT Sans Medium | 55 refs: article screens, channel management lists, change-login, Kodik ad, etc. |
| `res/font/varela_round.xml` | Varela Round (downloadable GMS font) | 8 refs (friendly accents) |
| `res/font/roboto_light.xml` | Roboto Light (downloadable GMS font) | 1 ref, preloaded |

Preloaded fonts array: `roboto_black`, `roboto_light`, `roboto_medium`, `varela_round`. Material3 text appearances are used throughout (`?textAppearanceBodyMedium`, `TitleMedium`, etc.).

### 2.5 Shapes / radii / component style cues

- **Buttons** (`AnixButton.*`): no uppercase (`textAllCaps=false`), letterSpacing 0.05, `cornerRadius` **20dp** (filled/through/unelevated; 24dp for `AnixButton.Bottom`), height **52dp** (48dp for `.Small`), horizontal padding 20–24dp.
  - `AnixButton.Unelevated` (primary CTA): **light** bg `@color/carmine` `#F04E5C`, text `#FFFFFF`, iconTint `#FFFFFF`, 20dp radius; **night** bg `#E0E0E0`, text `#111111`, iconTint `#111111`.
  - `AnixButton.Filled`: **light** bg `#F2F2F2`, text `?primaryTextColor` (`#212121`); **night** bg `#212121`, text `?primaryTextColor` (`#E0E0E0`). `AnixButton.Outlined` (transparent, 20dp), `AnixButton.Outlined.Grey` (text `?tertiaryTextColor`), `AnixButton.Text` (M3 text button, 24dp), `AnixButton.Through.Accent` (light: white bg, accent text; night: accent bg `#E0E0E0`, text `#111111`), `AnixButton.Through.Blue`, `AnixButton.Unelevated.Grey/Red/Yellow/Small/Tiny(Squared)`.
  - Night extra variants: `AnixButton.Bottom` bg `#424242`/text `#9E9E9E` (light: bg `#EEEEEE`/text `#757575`, 24dp radius); `AnixButton.Unelevated.Blue.Small` (light bg `#2196F3`/white text; night bg `#E0E0E0` + blue tint text).
- **Dialogs**: `DialogTheme` (parent M3 DayNight Dialog.Alert, no title, background `@drawable/bg_dialog`): light bg `#FEFFFF`, **28dp** radius, inset 16dp/24dp; night bg `#252525`, **12dp** radius + 1dp `#0DFFFFFF` stroke. Window min width 65%/90%, dim 0.6.
- **Bottom sheets** (`AppBottomSheetDialogTheme`, `bg_bottom_sheet`): bg `?backgroundColorSecondary` (`#FEFFFF` / `#252525`), fully rounded **28dp** (light) / **16dp** (night); drag handle `rounded_rectangle_bs` 32×4dp fully rounded (radius 32dp); bottom sheet peek 512dp, skipCollapsed.
- **Cards / images**: release posters `border_release_poster_*` (regular/small/medium/hero/hero_land/extra_small), rounded corners (commonly ~12–16dp; border_image_related), collection hero cover corner **24dp**, discover banner **16dp**, episodes card **16dp**, app-icon preview 20dp, app-icon dialog 26dp, editor toolbar 28dp.
- **Floating tabs bar** (`FloatingTabsBar`/`FloatingTabLayout`): pill container (`floating_tab_indicator.xml`) floating above content; active tab has pill surface (`fab_background` `#FFDAD7`/`#494458`) and accent `colorAccent` text/icon (light) / `#E8DEF8`-toned checked label.
- **Floating tab bar** (bottom): split "dock" + "pill" (see `menu/bottom.xml`); glass blur backdrop; action group rendered as circular floating search button (`FloatingTabAction`, 48dp-style) pinned at right; compact display mode when setting `bottom_navigation_compact` is on.
- **FABs**: `SmallFloatingActionButton`; back / more / search FABs are circular, 48–56dp; `ExtendedFloatingActionButton` for "Написать"/"Создать"/"Ещё случайный"; sheets use `AnixButton.Unelevated` etc.
- **Ripple/tonal surfaces**: `bg_button_ripple_24` (48dp circular ripple targets in header), `bg_info_fill_accent`, `bg_info_fill_red`, `bg_warning`, `chip_outline` (release genre chips), `bg_badge_notification` (red dot/badge with white 13sp count), `bg_header_update_icon`, `bg_continue_watching_play`.
- **Icons**: monochrome vector icons in `res/drawable/ic_*.xml`, tinted at runtime via `iconTintColor`/`iconAccentTintColor`. Gallery/selected states use paired outline/filled icons (`nav_*` selectors).
- **Dark mode switching**: settings `night_mode` dialog with options `Выключена` / `Включена` / `По умолчанию` (follow system) / `В режиме энергосбережения` + `Глубокий чёрный` switch (shown when night on). `ThemeSwitchTransition` animated switch.
- **Motion**: Lottie for logo/empty/loading/feedback (`res/raw/logo.json`, `ic_cat.json`, `sticker_*.json`, `release_comments_discussion.json`, `pulse_green.json`, etc.), shimmer skeleton loaders (`ShimmerFrameLayout` on Start; `discover_recommendations_skeleton`, `item_*_skeleton`), pooled Epoxy recyclers (`OwnPoolEpoxyRecyclerView`) on hero screens (release/profile/collection), smooth scroll helpers, theme-switch transition, snowfall overlay (`SnowfallView`) on the home header in winter season.
- **Edge-to-edge**: `fitsSystemWindows=false` everywhere; custom `StatusBarInsetsKt` / `DrawsUnderStatusBar`, scrims under status bar on hero screens (release/profile/collection/channel); transparent navigation bar.

---

## 3. Navigation

### 3.1 Bottom navigation (`res/menu/bottom.xml`, `FloatingTabBar`)

| # | id | Icon (drawable) | Label | Opens |
|---|---|---|---|---|
| 1 | `tab_home` | `nav_home` → `ic_home` / `ic_home_filled` | **Главная** | `HomeFragment` |
| 2 | `tab_discover` | `nav_discover` → `ic_discover` / `ic_discover_filled` | **Обзор** | `DiscoverFragment` |
| 3 | `tab_bookmarks` | `nav_bookmarks` → `ic_bookmarks` / `ic_bookmarks_filled` | **Закладки** | `BookmarkTabsFragment` |
| 4 | `tab_feed` | `nav_feed` → `ic_feed` / `ic_feed_filled` | **Лента** | `FeedFragment` |
| action | `tab_search` (group `floating_tab_bar_actions`) | `ic_search_alt` | **Поиск** (FloatingTabAction, right side) | Opens search overlay (`ReleaseSearchFragment` / `SearchFragment`) without changing tab |

- Reselecting a tab scrolls its list to top (`ScrollableToTop`). Search is an action, not a tab.
- `NavigationRail` (tablet/TV/D-pad) menu order: Главная, Закладки, Обзор, Лента + search header (`navigation_rail_search`); Profile/settings/notifications are reached via top header as on phone.
- Compact bottom bar setting: `bottom_navigation_compact` — "Компактный вид меню" (уменьшить размер основного меню).

### 3.2 Top header (`layout/include_main_header.xml` + `MainHeader`)

Height `?actionBarSize` 64dp, inside `Toolbar`, pinned in `AppBarLayout` (`scroll|enterAlways|snap`). Contains:
- Left: **logo** 48dp (`@drawable/logo`, day/night tinted vector via `drawable-night/logo.xml`), contentDescription "Anixart".
- Right cluster (48dp targets, `bg_button_ripple_24`):
  - **Continue watching chip** (`continue_watching`, hidden unless last watched exists & setting `home_continue_watching` on): 32dp poster + two-line caption (`iconAccentTintColor` 11sp bold, e.g. "Продолжить просмотр") and title (13sp bold) + 32dp circular play button (`ic_play`) with progress ring + 44dp close (`ic_close`, cd "Скрыть"). Click → opens last watched episode / release.
  - Contextual (visibility toggled per screen): `header_create_article` tonal pill button "Новая запись" (`ic_edit`), `header_create_channel` "Создать" (`ic_plus`), `header_refresh` icon button (`ic_refresh_20_rotate`), `header_update` capsule (32dp download icon + caption "Доступно обновление" + title "Обновить Anixart" + progress ring).
  - **Downloads** (`header_downloads`, visible when downloads feature active): 24dp `ic_download` + circular progress overlay; → `DownloadsFragment`.
  - **Settings** (`settings`, gear `ic_settings`, contentDescription "Настройки") → `MainPreferenceFragment`.
  - **Notifications** (`notifications`, `nav_notifications` bell selector, contentDescription "Уведомления") + badge `notification_count` (red, white 13sp count) → `NotificationsFragment`.
  - **Profile avatar** (`profile`, 32dp avatar, contentDescription "Профиль"/"Профиль заблокирован", optional `profile_ban_badge` 18dp at bottom-end) → own `ProfileFragment` (or `NeedAuthFragment`/auth when signed out).
  - Long-press on avatar opens overflow menu `res/menu/main_header_profile.xml` (TV variant `main_header_profile_tv.xml`): "Новая запись" (`header_profile_create_article`), "Мои друзья" (`header_profile_friends`), "Редактировать" (`header_profile_edit`).

### 3.3 Screens reachable from main navigation & profile

| Russian name | Fragment / Activity | Entry points |
|---|---|---|
| Главная | `HomeFragment` (tabs `HomeTabFragment`, `CustomFilterTabFragment`) | bottom tab 0 |
| Обзор | `DiscoverFragment` | bottom tab 1 |
| Закладки | `BookmarkTabsFragment` → `BookmarksTabFragment` ×8 | bottom tab 2 |
| Лента | `FeedFragment` → `MyFeedTabFragment` / `LatestFeedTabFragment` / `OwnChannelsFragment` | bottom tab 3 |
| Поиск | `SearchFragment` subclasses (`ReleaseSearchFragment`, `CollectionSearchFragment`, `ProfileSearchFragment`, `ArticleSearchFragment`, `ChannelSearchFragment`, `FeedSearchFragment`, `ProfileFriendSearchFragment`, `ChannelSubscriberSearchFragment`) | bottom bar search action / header search buttons / "Искать в глобальном поиске" |
| Фильтр | `FilterFragment`, results `FilteredFragment` | Обзор super menu, home tab settings, search filter icon |
| Популярное | `TopFragment` (tabs Онгоинги/Завершенные/Фильмы/OVA) | Обзор super menu |
| Расписание | `ScheduleFragment` | Обзор super menu |
| Коллекции (хаб) | `CollectionListFragment`; `CollectionProfileListFragment` ("Мои коллекции"); `CollectionFragment`; `CollectionEditorFragment` | Обзор super menu, bookmarks tab "Коллекции", release "В коллекцию", profile |
| Релиз | `ReleaseFragment` | Any release card / deep link / random |
| Эпизоды (выбор варианта) | `EpisodesFragment`, `TorlookFragment`, `EpisodesUpdatesFragment` | release "Смотреть" / continue watching |
| Плеер | `SwiftPlayerActivity` / legacy, `WebPlayerActivity`, `EmbedActivity`, third-party player, AnixPlayer | episode click, episode download for offline |
| Рекомендации | `RecommendationFragment` | Обзор "Рекомендации" |
| Смотрят сейчас | `WatchingFragment` | Обзор "Смотрят сейчас" |
| Связанные релизы | `RelatedFragment` | Release section "Франшиза"/related |
| Комментарии / Ответы | `CommentsFragment` → `ReleaseCommentsFragment`, `CollectionCommentsFragment`, `ArticleCommentsFragment`; `CommentRepliesFragment` etc. | Release, Collection, Article |
| Уведомления | `NotificationsFragment` | header bell |
| Настройки | `MainPreferenceFragment` + sub-screens | header gear |
| Загрузки | `DownloadsFragment`, `DownloadsReleaseFragment` | header download icon, episode download, notifications "Скачанные видео" |
| Профиль (свой/чужой) | `ProfileFragment` (+ many sub-screens, §4.5) | header avatar, any login/avatar/deep link |
| Записи (статьи) | `ArticleFragment`, `ArticleEditorFragment`, `ArticlePreviewFragment`, `ArticleSuggestionsFragment`, `ArticleRepostsFragment`, `ArticleVotesFragment` | feed, channels, profile blog, notifications |
| Каналы | `ChannelFragment`, `ChannelsFragment`, `OwnChannelsFragment`, `ChannelEditorFragment`, `ChannelSubscribersFragment`, `ChannelPermissionsFragment`, `ChannelBlocksFragment`, `ChannelMutesFragment`, `OwnChannelsFragment`, `SilentSubscriptionsFragment` | feed FAB "Создать", profile channels, search |
| Авторизация | `AuthActivity` (SignIn, SignUpHub, SignUp, Verify, Restore, QrSignIn, …) | "Пропустить"/login prompts, `NeedAuthFragment`, deep link |
| Обновление | `UpdateActivity` | Start, settings "Проверить обновления", force-update |

---

## 4. Screen-by-screen UI structure

Notation: `→` = opens; text in **bold** is exact Russian UI label; `id=` references Android resource ids for mapping.

### 4.1 Главная (Home) — `HomeFragment`, `fragment_tabs.xml`, `fragment_tab.xml`
- Header (include_main_header) inside AppBar; below it **FloatingTabsBar**: settings icon `tabSettings` (`ic_tab_settings`, cd "Настройки вкладки") + horizontally scrollable `FloatingTabLayout` (pill tabs, `TabLayoutMediator` with `ViewPager2`).
- Tabs (fixed order, `home_tabs_titles`): **Моя вкладка** (custom local filter tab, `CustomFilterTabFragment`), **Аниме** (Япония), **Дунхуа** (Китай), **Последнее**, **Онгоинги**, **Анонсы**, **Завершенные**, **Фильмы**, **OVA**.
- Tab content (`fragment_tab.xml`): `SwipeRefreshLayout` → Epoxy grid (`FlexibleLayoutManager`; span count adapts, grid helper); skeleton loaders; error include; endless scroll.
- Cells: `item_release_card` (poster, status chip, title, episodes "N эп.", rating + star, favorite heart), `item_release` (full-width variant with description/announcement; list mode), `item_bulletin` (important admin messages; actions), `item_discover_release_card`, `item_empty`/`item_error`.
- Interactions: tap release → `ReleaseFragment`; long-press tab → menu `tab_default.xml`/`custom_filter_tab` (**Назначить по умолчанию**, переименовать "Моя вкладка" via `ChangeCustomFilterTabNameDialogFragment`); `tabSettings` menu `home_tabs_settings.xml`: **Изменить вкладку по умолч.**, **Настроить мою вкладку** → `FilterFragment`.
- "Моя вкладка" empty state (`item_custom_filter_empty` + `dialog_custom_filter_hint`): title "Ваша вкладка позволяет выбрать то, что Вы хотите видеть на главной странице приложения", hint "Выберите с помощью фильтров то, что хотите видеть на своей вкладке. Изменения будут доступны только на этом устройстве.", hints about renaming (long press), setting default in appearance.
- Pull-to-refresh; `HeaderRefreshIndicator` (rotating refresh icon in header); scroll-to-top on reselect. Optional continue-watching chip in header.

### 4.2 Обзор (Discover) — `DiscoverFragment`, `fragment_discover.xml`
- Header + `SwipeRefreshLayout` → `BackdropNestedScrollView` with dynamic tinted backdrop driven by visible banner (`DiscoverBannerBackdrop`/`DiscoverBannerDimmer`, header icons tinted).
- Top **banner carousel** (`discover_interesting.xml`, `DiscoverBannerLayoutManager`, `item_discover_release_card`): autoplay banners from API, page indicator, tap → release/collection/external link. Banner placeholder title **Баннер**.
- **Super menu** (`discover_super_menu.xml`, horizontal `EpoxyRecyclerView` of `item_super_menu`): round icon tiles from API; handlers: 0 → **Популярное** (`TopFragment`), 1 → **Расписание** (`ScheduleFragment`), 2 → **Коллекции** (`CollectionListFragment`), 3 → **Фильтр** (`FilterFragment`), 4 → random release **Рандом** (`ReleaseFragment` random mode).
- Sections (each: header `item_release_section_header` with title + "Показать все" chevron, horizontal Epoxy carousel / column; hidden when empty):
  - **Рекомендации** (`Рекомендации`, → `RecommendationFragment`; empty block: "Продолжайте смотреть и оценивать аниме. Чем честнее выставлены оценки, тем точнее будут подобраны рекомендации." + button **Узнать подробнее**).
  - **Смотрят сейчас** (`label_watching_now`, → `WatchingFragment`).
  - **Обсуждаемое сегодня** (`label_discussed_today`, `item_discover_discuss`).
  - **Коллекции недели** (`collections_week`, → `CollectionListFragment`, cards `item_collection_small_card`/`item_collection`).
  - **Комментарии недели** (`comments_week`, `item_comment_card`).
  - **Footer** (`discover_footer`): row "Добровольное пожертвование" + "Бонусы в благодарность за поддержку" (`ic_crown`), "Мы ВКонтакте" (`ic_vk` + `ic_open_in_new`), "Мы в Telegram" (`ic_telegram` + `ic_open_in_new`).
- Loading skeleton (`discover_recommendations_skeleton`, `DiscoverBannerSkeletonRow`), error include.
- **Популярное** (`TopFragment`, `fragment_top_tabs.xml`): back + title "Популярное", `FloatingTabLayout` tabs **Онгоинги**, **Завершенные**, **Фильмы**, **OVA**; grid of `item_release_card`.

### 4.3 Закладки (Bookmarks) — `BookmarkTabsFragment`, `fragment_bookmark_tabs.xml`, `BookmarksTabFragment`
- Header + `FloatingTabLayout` tabs (8): **Коллекции**, **История**, **Избранное**, **Смотрю**, **В планах**, **Просмотрено**, **Отложено**, **Брошено**. Default tab configurable (`bookmarks_default_page`, setting in appearance/bookmarks). Tab selection persisted.
- Tab 0 "Коллекции": 2-col grid of `item_collection` (stacked cover card 16:9 with optional video, lock badge "Приватная" when private, counters `favorite_count` / `comment_count`, title, author avatar + login + meta); actions row `item_bookmarks_collections_actions`: **Все коллекции**, **Создать**; create collection FAB/flow.
- Other tabs: release grid (`item_release_card`) or list (`item_release`) per view-type setting; endless scroll, pull-to-refresh.
- Per-tab toolbar actions (via header/context): filter (announcements: **Неважно** / **Только анонсы** / **Исключить анонсы** + **Применить** — `bottom_sheet_bookmark_filter.xml`), sort (menu `bookmarks_sort.xml`: **По добавлению** — "От старых к новым"/"От новых к старым"; **По году** — "От старых к новым"/"От новых к старым"; **По алфавиту** — "От Я до А"/"От А до Я"; **По рейтингу** — "По возрастанию"/"По убыванию"; **Фильтр**), random release, global search, bookmark export/import (also in settings → data).
- Empty state (`item_bookmarks_empty`): **Ой, а тут ничего нет!**, `suggestion` per tab (e.g. "Добавляй понравившиеся аниме в избранное, чтобы не потерять", "Начни что-нибудь смотреть и это обязательно здесь сохранится", "Добавляй аниме, которые ты сейчас смотришь, в категорию «Смотрю»" …), buttons **Сбросить** (if filter active), **Перейти к коллекциям** / **Создать коллекцию** (collections tab). Filter no results: "К сожалению, не удалось ничего найти по заданным фильтрам".
- Footer (`item_bookmarks_footer`): text button **Искать в глобальном поиске**.
- History tab empties with same "Ой, а тут ничего нет!"; shares continue-watching chip in header.

### 4.4 Лента (Feed) — `FeedFragment`, `fragment_feed_tabs.xml`, `fragment_feed_tab.xml`
- Header + `FloatingTabLayout` (3 tabs): **Моя лента** (if not logged in → `NeedAuthFragment`), **Свежее**, **Управляемые** (`OwnChannelsFragment`).
- `fabContainer` FABs: **Написать** (`createArticle`, `ic_edit`, extended) → `BlogCreateDialogFragment` (reputation-gated: "Улучшить профиль", "Создание каналов по интересам", etc.) → `ArticleEditorFragment`; **Создать** (`createChannel`, `ic_plus`) → `ChannelEditorFragment`.
- Tab content: `SwipeRefreshLayout` + Epoxy list of article cards / channel widgets (`item_feed_channel`, `item_article_*`, `item_article_preview`), channel header/filter; floating button **Новые записи** (`update_available_button`, `ic_arrow_upward`) to load new posts; bottom `continueLayout`: **Продолжить** (`continueButton`); `item_feed_few_subscriptions` when few subs; empty state "Ой, а подписок-то нет!" (`title_no_subscriptions`), date range filter (`menu/feed_dates.xml`: none/day/week/month/year/whole time).
- Article card actions: open article, channel, profile, comments, tag, more (hide article, unmute, report, etc.).

### 4.5 Профиль (own and other's) — `ProfileFragment`, `fragment_profile.xml`, `ProfileUiController`
- Full-screen `CoordinatorLayout` with `SwipeRefreshLayout` → Epoxy `recycler_view`; under-status-bar cover (`ProfileCoverOverlay`, cover is image or `LoopVideoView`); floating circular `back` FAB and bottom `end_buttons` FABs (`search`); own profile `write` ExtendedFAB **Написать** (`ic_edit`); `deletedContainer` (ghost illustration `anixa_ghost`, "Профиль удалён", message, "Удалить из друзей").
- Header (`item_profile_header`):
  - cover (image/video, glow, rounded sheet overlap), avatar (image/video, ring) with online dot `isOnline` (`ic_online`), login + verified check (`ic_verified`) + badge icon/animation + score badge (`tvRatingScore`), online-more chevron ("Показать, сколько на проекте" → last seen).
  - registration date, status text, role chips (horizontal scroll), friends row: up to 3 friend avatars + `friendsText`; own: **Редактировать профиль** button (`btnEdit`, `ic_pencil`); other's: **Добавить в друзья** (`btnFriend`) / **Заявка отправлена** (disabled), blog notifications bell (`btnBlogNotifications`), message button (`btnMessage`, cd "Сообщение"), more (`btnMore`, cd "Ещё").
  - notices: friend request hint "Отправил(а) Вам заявку в друзья"; banned banner + **Подробнее**; deletion-requested banner + **Подробнее**; privacy notice "У пользователя установлены настройки приватности. Некоторая информация для Вас может быть недоступна."; incognito hint; blocked notice "Пользователь внес Вас в свой блоклист. Вы не можете просматривать информацию этого профиля."; deleted profile state.
- **Showcase** (`item_profile_showcase`, `ProfileShowcaseModelGroup`, `item_profile_showcase_chip/row`): horizontal chips row of sections with icons + pin markers: **Статистика** (`ic_equalizer`), **Списки просмотра**, **Оценки** (`ic_stars`), **Коллекции** (`ic_collection`), **Значки** (`ic_badge`), **Видео** (`ic_play_circle`), **Комментарии** (`ic_comment_bubble`); selected section preview below, with `showcase_all` link (**Все списки / Все оценки / Все коллекции / Все значки / Все видео / Все комментарии**); edit chip `btn_profile_section_settings` (pencil) toggles edit mode ("Готово"), drag/reorder badges; own profile can pin a section first (`profile_pinned_section_title` **Закрепить секцию**, hint "Закреплённая секция стоит первой и открывается при входе в профиль.").
  - **Статистика** (`item_profile_content_tab_statistics`): "В списках" donut gauge + legend (`list_watching`, `list_plan`, `list_completed`, `list_hold_on`, `list_dropped`), episodes count, "время просмотра", "Жанры / Аудитория / Тематика" preference values, "Динамика просмотра" bars (day_0..day_6), help buttons → dialog "Как работает статистика" + **Понятно**.
  - **Списки просмотра**: tabs Избранное / Смотрю / В планах / Просмотрено / Отложено / Брошено (grid/list of releases; empty "Пользователь не добавлял никаких релизов в этот список").
  - **Оценки**: tabs Оценённые / Неоценённые (`empty_release_voted` "Оценённых релизов нет", `empty_release_unvoted` "Все релизы оценены"), cards with your star score.
  - **Комментарии**: tabs **К релизам**, **К записям**, **К коллекциям** (`item_profile_vote_card` etc., comments with target context "к релизу"/"к коллекции"/"к записи в блоге"/"к записи на канале").
  - **Видео**: "Опубликованные" / "На модерации" (own) or all videos (other), video cards.
  - **Коллекции**: 2-col grid; own → "Мои коллекции" with create; other → public collections only, empty "У пользователя нет коллекций в публичном доступе".
  - **Значки**: grid of badge tiles (rarity tinted, Lottie on tap/claim), showcase badges pinned; screen `ProfileBadgeFragment`/"Значки" groups **Недавние**, **Закрепленные**, **Прочие**; badge detail bottom sheet (`bottom_sheet_profile_badge.xml`: rarity, name, description, availability, ownership %, timestamp, award card linking to release/collection, buttons **Как был получен**, **Все мои значки**, **Установить**/**Снять**, pin FAB); empty "Значков пока нет :(" + suggestion.
  - **Блог** (own profile): write FAB, feed of own articles ("Здесь появятся ваши записи", "Написать запись").
- **Настройки витрины** (`bottom_sheet_profile_showcase_settings.xml`): **Тема витрины**, **Закрепить секцию**, **Изменить порядок значков**; theme summary explains themes depend on taste stats after ≥10 completed releases; badge order "На витрине закреплено X из Y" (max 3 pins; ≥2 to reorder).
- **Other's profile "Ещё"** (`bottom_sheet_profile_more.xml`): **История никнейма** (if allowed), **Поделиться**, **Скопировать ссылку**, **Скрыть блог из ленты** / **Вернуть блог в ленту**, **Пожаловаться**, **Обработать** (moderators), **Заблокировать** / **Разблокировать** (confirm text "Вы действительно хотите заблокировать пользователя? …").
- **Own profile edit** (`ProfilePreferenceFragment`, "Редактировать профиль"): avatar/cover/status editor rows + preferences (`res/xml/preference_profile.xml`): **Никнейм** (change login; rules "От 3 до 20 символов…", cooldown, history), **Социальные сети**, **Отправить донат**; Приватность: **Режим инкогнито**, **Блоклист**, **Скрытые каналы**; Аккаунт: **Email**, **Пароль**, **Здоровье аккаунта** ("История нарушений и ограничений"; `ProfileHealthFragment` tabs "Аккаунт"/"Контент", "История модерации", statuses "Всё в порядке"/"Есть ограничения"/"Аккаунт заблокирован"); **Привязка к сервисам**: Яндекс, ВКонтакте, Telegram, Google (switches); **Выйти из учетной записи**; **Удаление аккаунта** (`ProfileDeletionPreferenceFragment`: timeline 1→2→3, confirm dialogs, password confirmation, **Запросить удаление аккаунта** / **Отменить запрос**).
- Sub-screens: `ProfileListsFragment`, `ProfileCommentsFragment`, `CollectionProfileListFragment`, `ProfileReleaseVoteFragment`, `ProfileReleaseVideosAllFragment`, `ProfileFriendsFragment` (search + **Мои друзья**/**Заявки в друзья**/**Исходящие заявки**/**Возможно, Вы подружитесь**; accept/cancel/hide/add/delete), `ProfileBlockListFragment` ("В моём блоклисте", **Разблокировать**), `ProfileSocialFragment` (**Социальные сети**), `ProfileChangeLoginHistoryFragment`, `ProfileRoleListFragment` ("Пользователи с ролью"), `ProfileBadgeFragment`, `ProfileHealthFragment`, `ProfileReleaseVideoAppealsFragment`, `ReleaseVideoAppealFragment`.

### 4.6 Релиз (Release page) — `ReleaseFragment`, `fragment_release.xml`, Epoxy `ReleaseUiController`
- Full-screen `CoordinatorLayout` → `OwnPoolEpoxyRecyclerView`; hero draws under status bar with backdrop poster + scrim; floating `back` FAB (top-left) and `more` FAB (bottom-right); random mode shows ExtendedFAB **Ещё случайный** (`ic_shuffle`).
- **Hero** (`item_release_hero.xml`): blurred background poster; poster card (image or `LoopVideoView`); title (RU) + original title; facts row: rating value + star + "Оценка X, N оценок" (e.g. "8.7, 12 тыс. оценок"), episodes ("196 из 196 эп.", "? из ?" when unknown), season/status, duration ("24 мин", "1 ч 40 мин"), episode duration ("эп. по 24 мин"), age rating; **watch strip**: play icon + **Смотреть** (or **Продолжить**/"Просмотрено до 12:00"/"Просмотрено целиком" caption, resume progress), announcement layout (clock + date for anons), **Недоступно** (cancel icon), **Недоступно в вашей стране**; caption badge **Новая** + text; **tiles** row: **В список** (`tile_list`, icon depends on status: plus/eye/time/check/close/pause), favorite heart + count (`tile_favorite`), comments bubble + count (`tile_comments`), **Подписка** (`tile_subscribe`, bell on/off, toggles episode notifications), **В коллекцию** (`tile_collection`, `ic_collection_add`).
- **Rating & lists** (`item_release_ratings.xml`, section "Оценки и списки"): average grade + votes, distribution bars 5→1, "Недостаточно голосов для отображения рейтинга" when few votes; **Ваша оценка** star picker (1–5, `vote_stars`) / your value + **Изменить**; "В списках у людей" total + avatars/counts. Voting confirmation dialog `dialog_rating_confirmation.xml`: stage 1 stars + **Отправить** / **Отмена**; stage 2 **Оценка принята**, "Поделись впечатлениями — что понравилось, а что разочаровало", comment field "Ваш комментарий", checkbox **Содержит спойлер**, **Отправить** / **Нет, спасибо**. Errors: "Вы не можете голосовать, поскольку ваш аккаунт заблокирован", "…зарегистрированы совсем недавно…", "Вы превысили дневной лимит на отрицательные оценки", "Произошла ошибка при отправке голоса.".
- Sections (each collapsible/empty-hidden): descriptions (`item_release_section_text`), **Франшиза** / related releases (`item_release_franchise`, → `RelatedFragment`, "N во франшизе"), **Рекомендуем также** (`item_recommended`), **Кадры** (`item_screenshot`), **Видео** (`item_release_video_tiles`, empty → "Ой, а тут пока ничего нет! Вы можете отправить нам заявку на добавление первого видео" + **Отправить заявку** → `ReleaseVideoAppealFragment`), **Подробности** (`item_release_details.xml`: Страна, Сезон, Эпизоды, Выход, Жанры, Студия, Режиссёр, Автор оригинала, Первоисточник), **Оценки и списки**, **Коллекции с релизом** (chips "В ваших списках", "Добавить в коллекцию" picker, horizontal collection cards), **Комментарии** panel (`ReleaseCommentPanel`/`ReleaseCommentsTile`: "Популярные и актуальные", comment previews, input "Ваш комментарий", **Спойлер**, **Правила**, send button) and link to full comments, **Списки**.
- **More sheet** (`bottom_sheet_release_more.xml`): **Ещё случайный релиз**, **Онлайн просмотр**, **Уведомления о сериях**, **Добавить в коллекцию**, **Поделиться**, **Скопировать ссылку**, **На главный экран**, **Пожаловаться**.
- **List picker** (`dialog_choose_status.xml`, `bottom_sheet_list_status.xml`, `popup_list_status.xml`): radio options for watch lists: Смотрю / В планах / Просмотрено / Отложено / Брошено (labels via `list_*`; title "Изменить статус"; status icons `ic_eye`, `ic_time`, `ic_check_circle_outline`, `ic_plus`, `ic_close_circle`, `ic_pause_circle_outline`). Toast on failure: "Не удалось изменить список, попробуйте ещё раз"; favorite: "Не удалось изменить Избранное, попробуйте ещё раз".
- **Adult warning overlay** (`include_adult_waring.xml`): see §7. **Unavailable overlay** (`include_release_unavailable.xml`): **Страница не найдена**, "Возможно, она была удалена и больше недоступна", **Вернуться назад**, **Удалить из закладок**.
- Tapping **Смотреть** → `EpisodesFragment` (or continue last watched); if no episodes/variants → error/streaming screens (`ReleaseStreamingPlatformFragment`; "Онлайн просмотр").
- Deep-link/extra: share/copy link `https://anixart.tv/release/{id}` style; shortcut "На главный экран" (toast "Ярлык добавлен на главный экран").

### 4.7 Эпизоды (Episodes / variant chooser) — `EpisodesFragment`, `fragment_episodes.xml`
- `AppBarLayout` with back, toolbar titles (two-line): title **Выберите вариант** (`title`, `state`; switches to selected voice/source), actions: `sort` (`ic_sort_ascending`), `workers` (`ic_workers` → озвучки/работники), `updates` (`ic_episodes_updates` → `EpisodesUpdatesFragment` "Статистика добавления"), `more` → menu `episodes.xml`: **Скачать все серии** / **Удалить скачанные (N)** / **Загрузки** (visible conditionally), **Отметить просмотренными** (`ic_done_all`), **Снять отметки** (`ic_remove_done`), **Скрыть виджет** / **Показать виджет** (`ic_eye_off`/`ic_eye`).
- Horizontal `ChipGroup` (filters/type quick chips) above `SuppressibleEpoxyRecyclerView`. Title state texts: **Выберите источник** / **Выберите вариант** (`choose_source`, `choose_type`, `title_choose_variant`).
- Grouped list: `item_episode_type_name` (voice/type header, e.g. "Озвучка"), `item_episode_type_with_channel` (channel widget card + article previews; hide via menu), `item_episode` rows: primary "Серия 1", secondary "Просмотрено до 12:00" / "Просмотрено целиком", watched check, quality mark, "филлер" badge, download button (idle `ic_download`, progress ring, downloaded/queued/failed state) + more button (report, etc.). Hint card `item_episode_hint`: "Если серия не запускается ни через какой видеоплеер, попробуйте сменить источник, если это доступно. Любая реклама в видео к приложению отношения не имеет."
- Pinned type (`ic_pin`/`ic_pin_off`, "Закрепить"/"Открепить"), sort options array `episode_type_sort_options` = Все / Озвучки / Субтитры.
- Tapping episode → player choice dialogs:
  - `dialog_choose_player.xml` ("Выберите плеер"): radio cards `item_web_player` (**Веб-плеер** — "Просмотр в плеере источника. Стандартный вариант."), `item_swift_player` (**Встроенный плеер** — "Простой и удобный, не требует отдельного скачивания."), `item_third_party_player` (**Сторонний плеер** — "Просмотр в любом плеере, который установлен на вашем устройстве."), `item_anix_player` (**АниксПлеер** — "Требовательный и продвинутый плеер с наилучшим качеством."); "Показать все варианты"; checkbox **Спрашивать всегда**.
  - `dialog_choose_quality.xml` ("Выберите качество"): radio list: Максимально доступное, Минимально доступное, Стандартное, Низкое, 480p (Среднее), 720p (Высокое), 1080p (Очень Высокое), 1440p, 2160p; **Спрашивать всегда**.
  - Source dialog ("Выберите источник") with `item_source` (source name + hint), third-party player dialog, `dialog_choose_third_party_player.xml`, `dialog_choose_player_rewind_time.xml` (default opening rewind 10s.. / "Перемотка опенинга").
  - Download flow: `dialog_download_episodes.xml` ("Скачать видео", quality, scope "Все · N" / "Непросмотренные · N", size estimate, builtin vs external downloader), disclaimers "Вы скачиваете видео на свое устройство…" / "Вы открываете видео, которое размещено на стороннем источнике…".
  - `dialog_need_auth.xml` if auth required; errors "Доступных серий не найдено…", "Доступных источников просмотра не найдено…", "Доступных вариантов просмотра не найдено.", "Не удалось скачать серию. Попробуйте выбрать другой источник.".
- **Torlook** (`fragment_torlook.xml`): "Поиск торрентов" / "В поисковой системе Torlook", help icon, query dropdown, filter, chips, torrent list (`item_torlook*`), disclaimer `on_torlook_disclaimer`, magnet errors; entry via episodes `more` (with disclaimer).

### 4.8 Плеер (Players)

**SwiftPlayerActivity** (new built-in; Media3/ExoPlayer; `activity_player.xml`, `playback_control.xml`, `player_sheet.xml`; legacy variant uses `playback_control_legacy.xml`):
- Video `PlayerView` + overlays: `skip_segment_area` (chip **Пропустить** / **Пропустить опенинг** / **Пропустить эндинг**), `loading_overlay` (spinner + `loading_stage` + `loading_detail`: "Открываем серию", "Получаем ссылку на видео", "Ссылка на видео устарела, получаем новую", "Подключаемся к серверу видео", "Загружаем видео", "Сервер видео не отвечает", "Повтор 1 из 2 через 5 сек", "Ждём ответа · N сек", speed), `speed_indicator`, `seek_number` (seek preview), `exit_hint` "Нажмите «Назад» ещё раз, чтобы выйти".
- Controls (`playback_control.xml`, auto-hide; lockable):
  - Top bar: close (`ic_player_back`, "Выйти из плеера"), title (`PlayerTitleView` with episode name + "филлер" badge), lock button ("Заблокировать панель"/"Разблокировать панель", `ic_player_unlock`/`ic_player_lock`).
  - Center: previous / PlayPause / next (cd "Предыдущая серия", "Следующая серия") + fast rewind / skip-opening button (`ic_player_rewind_fast`, label "Перемотать" / "Пропустить опенинг").
  - Bottom: progress row (position, `PlayerTimeBar` with buffered/seek preview, duration), controls row: speed button (`Скорость 1.0x`), quality button (`Качество 720p` / "с улучшением"), PiP (`ic_player_picture_in_picture`, "Картинка в картинке"), resize mode (`ic_player_resize_stretch`, "Масштаб").
  - Lock view (`lock_view`): `ic_player_lock` + "Разблокировать панель" when locked.
- **Sheet** (`player_sheet.xml`, `PlayerSheetLayout`/`PlayerSheetCard`/`PlayerSheetPages`): draggable side/bottom sheet with pages — Speed (`speed_slider`, labels, note "С улучшением доступно до %s"), Quality (`PlayerQualityList` rows; enhancement row "Улучшение" + switch + note "Картинка станет чётче" / "Доступно для %s"), plus skip segments / tracks handled by sheet pages.
- Gestures (`PlayerGestureController`, `PlayerSwipeSeek`, `PlayerTapSeek`, `PlayerSeekShade`): tap to toggle controls, double-tap seek ±10s, horizontal swipe seek, vertical swipe brightness/volume, pinch zoom.
- PiP (`PlayerPictureInPicture`), audio focus, remote/TV controls (`PlayerRemoteControl`, hotkeys, `playback_control_tv.xml`), orientation lock option (`player_only_horizontal_orientation`), autoplay next (`auto_play`), opening rewind time (`selected_player_rewind_time`), DNS fallback (`player_dns_fallback`, `player_dns_error_simulation`), Anime4K enhancement shader pipeline (assets `anime4k/*.glsl`, `Anime4K*` classes; presets/tier; `dialog_video_enhancement_info.xml`).
- Errors (`PlayerErrorDialogs`, `PlayerErrorTextKt`): title **Ошибка**, message (e.g. "Произошла ошибка во время воспроизведения.", "Не удалось начать воспроизведение.", DNS help texts "Не удалось подключиться к серверу источника…"), buttons **Повторить**, **Выйти**, **Включить DNS**, **Показать технические подробности** (dialog with `label_error_code`, `label_error_description`, `label_error_time`, `label_player_url`, `label_stream_url`, `label_video_quality`, `label_device`, network info, `label_private_dns`, `label_fallback_dns`, copy button).
- `AppTheme.SwiftPlayer` uses `Theme.Material3.Dark.NoActionBar` always dark (player is dark-only).

**WebPlayerActivity** (`activity_web_player.xml`): WebView loading source embed, AdBlock from `assets/adblock.txt` + `player_default.html`/`player_youtube.html`/`index.html`/`no_connection.html`; errors `web_player_error_code` "Код ошибки: %1$s"; player speed button; menu to open in external player / browser.
**EmbedActivity/KodikAdActivity**: PiP/internal embed and Kodik ad handling (`dialog_kodik_ad_disclaimer.xml`, `dialog_kodik_video_quality.xml`), TV ad activity.
**AnixPlayer / third-party**: external app launch (MX Player, VLC, AnixPlayer package `com.swiftsoft.anixart.player`), install prompts ("Загрузка АниксПлеер", "АниксПлеер не установлен" …), playlist creation.

### 4.9 Поиск (Search) — `SearchFragment` + `fragment_search.xml`
- Screen: `RelativeLayout root` → `CoordinatorLayout` → `AppBarLayout` with inline search bar: back (`ic_back`), `AppCompatEditText etSearch` hint **Поиск аниме** (`search_bar_text`), voice search (`ic_voice`; unsupported message "К сожалению, ваше устройство не поддерживает голосовой поиск"; listening "Говорите"), clear (`ic_close`), filter (`ic_tune` → `FilterFragment`). Below: Epoxy recycler, progress, error include. Search is its own fragment pushed over the current tab (bottom bar can hide).
- Idle/history: header **История поиска** (`history_of_search`, clear all), rows `item_search` (clock icon + query), related/global entries (`item_search_related` with "Перейти"), "Другие результаты" (`result_of_search_other`).
- Query results: header **Результаты поиска** (`result_of_search`), release cards; empty state `item_search_empty`: **По Вашему запросу ничего не найдено** + button **Искать в глобальном поиске**; stale results indicator "Результаты устарели"; error toast "Что-то пошло не так, попробуйте позже".
- Typed search entry points (from other screens): "Поиск аниме", "Поиск коллекций", "Поиск моих коллекций", "Поиск пользователей", "Поиск среди друзей", "Поиск записей", "Поиск каналов", "Поиск блогов", "Поиск записей и блогов", "Поиск среди подписчиков", "Поиск коллекций пользователя", "Поиск в «%s»".
- `item_search_channel`: avatar, title, subscriber count, **Подписаться** / **Отписаться** button.
- **Фильтр** (`FilterFragment`, `fragment_filter.xml`): AppBar back + "Фильтр" + copy-link icon (cd "Скопировать ссылку на фильтр"; toast "Ссылка на фильтр скопирована"); scroll form: hint card (`item_custom_filter_hint_big`), fields (click opens picker sheets/dialogs): **Страна**, **Категория** (type), **Жанры** (+ matching hint "Покажем релизы хотя бы с одним выбранным жанром." / "Покажем релизы со всеми выбранными жанрами…" / exclude hint; warning if too many), **Исключить закладки** (+ hint), **Варианты озвучек**, **Студия**, **Первоисточник**, **Года**, **Сезон**, **Эпизодов**, **Статус**, **Длительность эпизода**, **Возрастное ограничение**, **Сортировка** (+ hint); bottom bar: **Сбросить** / **Применить**; overflow: **Установить для «Моя вкладка»**. Pickers: `bottom_sheet_choose_genres.xml`, `bottom_sheet_choose_items.xml`, `choose_types`, `dialog_choose_years.xml`, `dialog_choose_status.xml`, `dialog_choose_type.xml`, `dialog_torlook_filter.xml`; `SingleChoiceBottomFragment`.
- **FilteredFragment** (`fragment_filtered.xml`): AppBar back + "Фильтр" + **Изменить** + more; list of filtered releases (same cards), empty "Ой, а тут ничего нет!" / `item_filtered_empty`.
- `ReleaseSearchFragment` supports search-by modes + sorting/filter by category/status/genres/voice/year; `search_params` "Параметры поиска".

### 4.10 Расписание (Schedule) — `ScheduleFragment`, `fragment_schedule.xml`
- AppBar: back + title **Расписание** (`schedule`). Content: Epoxy list → dismissible hint card `item_schedule_hint` (text `schedule_hint`: "В расписании указны дни недели, в которые выходят новые серии представленных релизов в Японии и Китае. Уже переведенные серии в озвучке и субтитрах появляются позже."; close `ic_close_circle`), then 7 day sections (HeaderModel `item_header`: **Понедельник**, **Вторник**, **Среда**, **Четверг**, **Пятница**, **Суббота**, **Воскресенье**; today highlighted with `isToday` badge "сегодня").
- Each day: horizontal carousel (`ScheduleCarousel`, `Carousel.Padding(16,8,16,0,16)`) of `item_schedule.xml` cards: `CardView` with poster, title, `episodes` ("N эп." / released info), click → `ReleaseFragment`. Separator between days. No pull-to-refresh layout in XML (single fetch, error state). Entry: Обзор super menu ("Расписание"); `analytics_section_schedule`.

### 4.11 Коллекции (Collections)
- **Hub** `CollectionListFragment`, `fragment_collections.xml`: AppBar back + title **Коллекции** + search icon + header button **Создать** (`ic_plus`); `SwipeRefreshLayout` + Epoxy list; FAB **Создать** (`createContainer`). Sections from `CollectionListUiController`: **Созданные вами** (`collections_hub_your`), **Под ваш вкус** (`collections_hub_recommended`), **Популярные за неделю** (`collections_hub_weekly`), each with horizontal cards and **Показать все**; match percent badge ("Совпадение N%%"); empty "Здесь пока пусто"; sort menu `collections_hub_sort.xml` (**Популярные**, "Популярные за всё время", "Популярные за сезон", "Популярные за год", **Новые**, **Случайные**, "Сначала последние"). Cards `item_collection` (stacked cover: `stack_back`/`stack_front`/`card` with `LoopVideoView`, lock badge, favorite/comment counters, title, author row, meta), `item_collection_small_card`, `item_collection_new_tile` ("Новая"/"С этим релизом").
- **Collection page** `CollectionFragment`, `fragment_collection.xml`: full-screen Epoxy (like Release/Profile) with `focus_holder`, `status_bar_scrim`, error, `include_collection_stubs`; floating back FAB, edit FAB (own collections, `ic_settings`, cd "Настройки"), more FAB (menu `collection.xml`: **Поделиться**, **На главный экран**, **Пожаловаться**; own also edit/delete). Hero `item_collection_hero.xml`: backdrop poster, cover card (image/video, 24dp corners), title, author avatar + login, facts: releases count, "обновлена", "создана" (tap "Показать точные даты" → `bottom_sheet_collection_dates.xml` with date/time), watch strip **Случайный релиз** (`ic_shuffle`) + caption ("Просмотрено X из Y"), tiles favorite (count, toggles bookmark), comments (count), **Поделиться**; `private_notice` "Закрытая коллекция — её видите только вы". Sections: description, releases list (`collection_titles` = **Релизы**, items `item_collection_lists`, item counts, watched caption), comments (`CollectionCommentsFragment`), related collections.
- **Collection editor** `CollectionEditorFragment`, `fragment_collection_editor.xml`: AppBar back (warn discard: "Если вы закроете эту страницу, данные могут не сохраниться. Вы уверены?"), title **Создание коллекции** / **Редактирование коллекции** (`screenTitle`); scroll editor (`CollectionEditorUiController`): cover picker (hint "JPG или PNG, 16:9", "Выберите обложку коллекции" error), title field (helper "От 10 до 60 символов"), description (≤5000), "Доступ" section: private switch (**Приватная**, summary "Другие не смогут открыть коллекцию"), releases picker (min 1; reorder "Переместить выше/ниже", "Убрать из коллекции", "Добавить релиз"), delete button (`ic_trash_outline`, "Удалить коллекцию?" confirm); sticky bottom `save` button **Создать коллекцию** / **Сохранить** (`AnixButton`).
- **Collection picker** (`bottom_sheet_collection_picker.xml`, `CollectionPickerBottomFragment`): opens from release "В коллекцию" / "Добавить в коллекцию"; title "Добавить в коллекцию", search "Найти среди своих", list of own collections with checkbox + "Заполнена: X из Y", inline **Создать** ("Новая коллекция" / "С этим релизом"), undo snack "Отменить", toasts "Добавлено в «%s»" / "Убрано из «%s»".
- **CollectionProfileListFragment** (`fragment_collections_profile.xml`): "Мои коллекции" + search + create; `CollectionSearchFragment` "Поиск моих коллекций".

### 4.12 Уведомления (Notifications) — `NotificationsFragment`, `fragment_notifications.xml`
- AppBar: back, title **Уведомления**, `more` ("Ещё") → menu `notifications_actions.xml`: **Настройки уведомлений** (→ `NotificationsPreferenceFragment`), **Очистить уведомления**; filter menu `notifications_filter.xml`: **Все уведомления**, **Только эпизоды**, **Только релизы**, **Только записи**, **Только дружба**, **Только ответы**.
- `SwipeRefreshLayout` + Epoxy list of `item_notification`: image card (poster/avatar/collection cover), type indicator icon (colored), message (HTML formatted), date, unread dot (`ic_dot`), spoiler block (`tvSpoilerHint` "В ответе на ваш комментарий может содержаться спойлер." + `tvSpoilerAction` "Нажмите, чтобы прочитать"); stacked notifications (`NotificationStack`, `item_notification_stack_toggle`, swipe "Удалить %1$d"). Swipe actions: delete (red `ic_trash_outline`, "Удалить"/"Удалить N"). Tap → release/article/comment/profile/collection.
- Empty: `item_notification_empty` **Нет уведомлений**; banners `item_notifications_disabled` (title **Включите уведомления**, text "Чтобы уведомления начали приходить, перейдите в настройки уведомлений и укажите те уведомления, которые вы хотите получать", button **Открыть настройки**) and `item_notifications_push_disabled` (**Push-уведомления отключены**, text "Включите их, чтобы ничего не пропускать. Откройте настройки системы и разрешите их отправку.", **Открыть настройки**).
- Notifications settings (`res/xml/preference_notifications.xml`, `NotificationsPreferenceFragment`, title "Настройки уведомлений"): categories **Уведомления о сериях** (Получать уведомления / О выходе новых серий; **Уведомления из списков**; **Уведомления от озвучек**; **Настроить уведомления по отдельным релизам**; **Получать только одно уведомление**), **Уведомления о новых релизах** (связанные релизы), **Уведомления о новых записях** (каналы/блоги + **Каналы и блоги без уведомлений**), **Уведомления о комментариях** (ответы, комментарии своих коллекций, комментарии своих записей), **Уведомления о жалобах** (Push о результате), **Категории уведомлений** (системные настройки). System channels: "Записи каналов", "Ответы и комментарии", "Новые серии и релизы", "Друзья", "Прочее".

### 4.13 Настройки (Settings) — `MainPreferenceFragment` (`preference_main.xml`) + sub-screens
Top bar: back + title **Настройки** (`settings`). List (`preference_regular.xml` rows with icon/text/chevron, category headers in accent color, `preference_footer` version):
1. **Тёмная тема** (`night_mode`) — opens `SingleChoiceDialog` (Выключена / Включена / По умолчанию / В режиме энергосбережения) with `dialog_night_mode_deep_black.xml` row **Глубокий чёрный** + `MaterialSwitch`; animated theme switch; summary shows mode and optional "· Глубокий чёрный".
2. **Уведомления** — "Новые серии и релизы, записи, комментарии" → `NotificationsPreferenceFragment`.
3. **Воспроизведение** — "Видеоплеер, качество" → `PlaybackPreferenceFragment` (`preference_playback.xml`): category **Встроенный видеоплеер**: **Время перемотки опенингов во встроенном плеере** (`title_player_rewind`, default 10s options), **Горизонтальное положение** (switch), **Автовоспроизведение** (switch), **Резервный DNS** (switch), **Эмуляция ошибки DNS** (switch); category **АниксПлеер**; category **Сторонний видеоплеер**; category **Дополнительно**: **Продолжать с прошлого просмотра** (switch), **Непроверенные источники** (switch); category **Источники видео**: **Качество видео Kodik**, quality selectors (priority).

| Sub-screen | Items (title + summary) |
|---|---|
| **Загрузки** (`DownloadsPreferenceFragment`, `preference_downloads.xml`) | **Загрузка видео**: **Только по Wi-Fi** ("В мобильной сети загрузка дождётся Wi-Fi"); **Место на устройстве**: storage volume rows (internal/external + free space), **Сохранять в папку «Загрузки»** (switch), **Папка загрузок**, **Удалить все загрузки** ("Скачанные видео и очередь") |
| **Внешний вид** (`AppearancePreferenceFragment`, `preference_appearance.xml` + custom rows) | **Иконка приложения** (`app_icon_title`; options Основная / Классика / Мечта / Иней via `dialog_app_icon.xml` "Иконка «%s»", "Поставить её вместо нынешней?", **Позже**/**Установить**); **Вид отображения релизов** (`view_type`: Список / Карточки, `preference_view_type.xml`); **Вкладка на главной по умолчанию** (`home_default_page`, list `home_tabs_titles`); **Продолжить просмотр** (switch); **Компактный вид меню** (switch); **Скрывать виджеты каналов** (switch) |
| **Данные и память** (`DataPreferenceFragment`, `preference_data.xml`) | **Управление закладками**: **Импорт закладок** ("Загрузить закладки в приложение со сторонних ресурсов"), **Экспорт закладок** ("Выгрузить закладки из приложения отдельным файлом на свое устройство"; dialogs `dialog_bookmarks_import.xml`, `dialog_bookmarks_export.xml`, sort menu `bookmarks_export_sort.xml`); **Кэш**: **Размер кэша изображений**, **Очистить кэш** (confirm **Очистить кэш?** → **Очистить**, progress "Выполняется очистка…", restart dialog "Требуется перезапуск" with **Перезапустить**/**Позже**) |
| **Реклама** (`AdPreferenceFragment`, `preference_ad.xml`) | **Показывать рекламу Kodik** (switch; summary notes 480p cap), **Показывать рекламу в Веб-плеере** (switch + AdBlock note), **Показывать рекламу после закрытия плеера** (switch), **Показывать нижний баннер** (switch) + sponsor-disabled summaries; footnote: "Обратите внимание, что реклама, которая показывается при воспроизведении видео, к приложению отношения не имеет…" |
| **Дополнительно** (`AdditionalPreferenceFragment`, `preference_additional.xml`) | **Режим экономии ресурсов** (switch, "Уменьшает количество анимаций для повышения производительности."), **Альтернативное соединение** (dialog: Всегда включено / Автоматически… / Всегда отключено; warning "Меняйте только по рекомендации службы поддержки."), **Очистить веб-кэш** (switch/row) |
| **Помощь** | opens FAQ URL (browser) |
| **Правила сообщества** | opens community rules URL |
| **Проверить обновления** | → `UpdateActivity` |
| **Сообщить об ошибке** | email chooser with device info ("Отправить Email"; error "Не найдено приложение для отправки Email") |
| Footer | "Версия 11.2 Сборка 26122510" |

- **Редактировать профиль** (`ProfilePreferenceFragment`) is opened from the own-profile button and is a separate screen (source in `ui/fragment/main/preference/`, XML `preference_profile.xml`): rows and sections listed in §4.5; it owns privacy, account security, linked services, logout and account deletion.

### 4.14 Авторизация / регистрация — `AuthActivity`, `activity_auth.xml`, `ui/fragment/auth/*`
`AuthActivity` (theme `AppTheme.Auth`; light `#FFFFFF` bg / night `#121212`; edge-to-edge, `activity_container` with gradient/status-bar scrim) hosts a `FragNavController` stack:
- **SignInFragment** (`fragment_sign_in.xml`, root): scroll column with `auth_header` (Lottie `logo` + app name **Anixart**), **Войти с помощью** label, Material buttons (`button_sign_in_with.xml` outlined): **QR-код с телефона** (`ic_qr_code`), **Яндекс**, **ВКонтакте**, **Telegram**, **Google**; `unavailable_auth_methods_help` (e.g. "Вход через …"); **Почта или никнейм** (`ic_email`); `sign_up_button` inline row **Нет профиля?** + **Регистрация**; **Пропустить** (skip auth → Main as guest); `terms_text` legal line.
- **SignInEmailFragment** (`fragment_sign_in_email.xml`): back; "С возвращением" / "Войдите, чтобы продолжить"; fields **Почта или никнейм**, **Пароль** (with password toggle); **Забыли пароль?** + **Восстановить** → Restore; **Нет профиля?** + **Регистрация**; primary button **Войти**. Errors: "Пользователь не найден", "Неверный пароль", "Пароль не указан".
- **SignUpHubFragment** (`fragment_sign_up_hub.xml`): logo + "Anixart", **Регистрация с помощью**: Яндекс, ВКонтакте, Telegram, Google, **Почта**; **Уже есть профиль?** + **Войти**; **Пропустить**; terms text.
- **SignUpFragment** (`fragment_sign_up.xml`, email sign-up): back; "Создать профиль" / "Это займёт меньше минуты"; fields **Никнейм** (live availability + `LoginSuggestionsView`: "Похожие варианты", "Доступные варианты", "Показать другие", "Выбрать"), **Email**, **Пароль**, **Повторите пароль**; **Уже есть профиль?** + **Войти**; consents block: checkbox 1 = `auth_registration_terms_consent` (links to Пользовательское соглашение + Политика конфиденциальности + Согласие на обработку ПД), checkbox 2 = `auth_registration_dissemination_consent`; `consents_required_text` "Чтобы создать профиль, примите пользовательское соглашение и дайте согласия выше."; primary **Создать профиль**. (Inline link click opens `auth_consent_link_dialog_title` "Подтвердите согласие" with **Подтверждаю** / **Отказаться**.)
- **SignUpWith{Google,Telegram,Vk,Yandex}Fragment / SignUpCustom** (`fragment_sign_up_custom.xml`): title **Почти готово**, subtitle ("Осталось придумать никнейм" / "Осталось придумать никнейм и указать почту"), nickname (+suggestions), email (social sign-ups), consents, **Создать профиль**. Social flows may open provider web/SDK and return results ("Этот аккаунт … уже привязан к другой учётной записи", "Не удалось авторизоваться через …").
- **VerifyFragment** (email code): title **Подтвердите почту** (`auth_verify_email`), hint "На Ваш Email было отправлено письмо с кодом подтверждения. Пожалуйста, введите его в поле ниже.", code inputs, resend timer (`dialog_confirm.xml` "Отправить ещё раз", `auth_code_resend_after`), "Не получили код?" → `auth_code_resend_action` **Отправить ещё раз**, spam hint "Код всё ещё не приходит? Проверьте папку «Спам»" (+ extended text), errors "Неверный код.", "Код более не действителен.", "Новый код был успешно отправлен.".
- **RestoreFragment** (`fragment_restore_pass.xml`): back; title **Забыли пароль?**, subtitle "Укажите никнейм или почту, к которой привязан ваш профиль"; field **Почта или никнейм**; **Новый пароль**; **Повторите пароль**; button **Продолжить**; → `RestoreVerifyFragment` (code verify, same Verify UI) → new password.
- **QrSignInFragment** (`fragment_qr_sign_in.xml`): QR card (`qr_image`, placeholder `ic_qr_code`, progress), title **Вход с телефона**, steps: 1 "Наведите камеру телефона на QR-код", 2 "Откройте ссылку — запустится Anixart", 3 "Введите на телефоне этот код:" + 4 pin digit tiles; `status_text` ("Ссылка открыта на телефоне — введите на нём код" / "Вход отклонён на телефоне. Мы показали новый QR-код." / expired etc.); buttons **Новый QR-код**, **Другие способы входа**. Entry from SignInFragment button **QR-код с телефона**.
- **QrSignInConfirmFragment** (`fragment_qr_sign_in_confirm.xml`): opened on already-signed-in device via `/sign-in/qr` deep link; top bar back; content: "Войти на другом устройстве?", account row (avatar), device row (`ic_devices` + name + location, "Неизвестное устройство"), "Введите код с экрана устройства" + OTP 4 digits, `pin_error`, warning "Вводите код, только если сами видите его на своём устройстве. Никому его не сообщайте.", buttons **Разрешить вход** / **Отклонить**; result state (icon + title "Вход подтверждён" / "Вход отклонён" + text + button).
- **NeedAuthFragment** (`fragment_need_auth.xml`) for tabs/screens requiring login: Lottie animation, title "Еще не с нами?!", text "Войдите или создайте профиль, чтобы открыть для себя весь функционал приложения!", button **Авторизация** (`reg_button`). `dialog_need_auth.xml` is a dialog variant: same title/content, buttons **Позже** / **Авторизация**.
- Legal URLs: terms, privacy policy, personal data processing consent, personal data dissemination consent are opened in in-app browser/custom tab via `AuthLegalConsentUtilsKt` (`AuthLegalLink`). Long legal texts are in `strings.xml` under `auth_*`.

### 4.15 Статьи и каналы (Articles / Blogs / Channels)
- **ArticleFragment** (`fragment_article.xml`): AppBar back + "Запись" + more; `SwipeRefreshLayout` + Epoxy article; `articleNotFound` "Запись не найдена"; bottom comment input bar (`sendMsgPanel`): EditText hint "Ваш комментарий", length warning "Ваш комментарий слишком длинный. Краткость – сестра таланта!", actions row buttons **Спойлер** (`ic_spoiler_20`) and **Правила** (`ic_assignment_20`), send (`ic_send`, progress). Blocks (`item_article_*`): header, paragraph, image/media, delimiter, quote, list, embed, separator, tags, footer (channel row, rating/votes, comments, reposts, share, mute article, edit/delete for owner), article preview/banner/repost/deleted/unsupported blocks; expand/collapse long posts (**Показать ещё** / **Скрыть до предпросмотра**).
- **ArticleEditorFragment** (`fragment_article_editor.xml`): AppBar: back (discard warning "Если вы закроете эту страницу, данные могут не сохраниться. Вы уверены?"), channel selector (avatar + channel title + chevron), undo/redo, revert-to-saved (`ic_editor_revert` + dot), **Далее**; scroll editor (`EditorBlocksLayout`: paragraph/header/list/quote/delimiter/media/embed blocks; `EditorToolbarView` bottom floating toolbar adding blocks, formatting), progress/error.
- **ArticlePreviewFragment** (`fragment_article_preview.xml`): AppBar back, channel avatar + title "Новая запись" + channel title, button **Опубликовать**; scroll: "Параметры" section with switch row "Подпись автора" + summary "Пользователям будет видна пометка с именем автора"; rendered article preview + rules link; banner "Так запись будет выглядеть после публикации".
- **ChannelFragment** (`fragment_channel.xml`): `SwipeRefreshLayout` + Epoxy channel page (cover/banner, avatar, title, verified, description, subscribers count, **Подписаться** / **Отписаться** + bell notifications, channel link/share, tabs-like filter of posts); `createArticle` FAB **Написать** (managers); floating back FAB, bottom FABs edit (`ic_settings`, managers) and search; `channelNotFound` "Канал не найден" + **Вернуться назад**; error.
- **ChannelsFragment** (`fragment_channels.xml`): back + "Каналы" + search; list of channels (`item_channel`, `item_channels_title`, empty `item_channels_empty`), create FAB **Создать**.
- **OwnChannelsFragment** (`fragment_own_channels.xml`, feed tab "Управляемые"): nested scroll + Epoxy list of own/managed channels with filter (`menu/own_channels_filter.xml`), empty `item_own_channels_empty` ("Ой, а управлять-то нечем!", "Создай свой первый канал прямо сейчас").
- **ChannelEditorFragment** / `fragment_channel_editor.xml` (+ `include_channel_editor_header/settings`): cover (16:9) & avatar pickers ("Добавить аватар"; "Обложку и аватар меняет только создатель канала"), title (5–60 chars), description (≤1000), category/links; section settings for **Виджет в озвучке** (show widget switch, post type По хронологии, post count), **Блоклист**, **Администраторы**, **Подписчики**, **Скрытые каналы**, delete channel (confirm chain: "Удалить канал?" → "Удалить навсегда").
- **ChannelSubscribersFragment / ChannelPermissionsFragment (Администраторы) / ChannelBlocksFragment (Блоклист) / ChannelMutesFragment / SilentSubscriptionsFragment / ChannelProfile lists** (`fragment_channel_subscribers.xml`, `fragment_channel_permissions.xml`, `fragment_channel_blocks.xml`, `fragment_channel_mutes.xml`, `fragment_silent_subscriptions.xml`) — simple list screens with search and user rows (add admin, block/unblock, mute/unmute).
- **CommentsFragment** (`fragment_comments.xml`) / `ReleaseCommentsFragment`, `CollectionCommentsFragment`, `ArticleCommentsFragment` and their replies/votes variants: AppBar back + "Комментарии" + **Написать**; sort menu (`comments_sort.xml`: **Сначала новые**, **Сначала старые**, **Сначала популярные**); Epoxy comment list (`item_comment`, `item_comments`, `item_no_comments` "Нет комментариев"); bottom input bar identical to ArticleFragment; comment item actions: vote up/down (`ic_thumb_up`), reply, more (copy, edit, delete, report, process), spoiler overlay "Нажмите, чтобы прочитать", "Нажмите, чтобы скрыть", warnings "Комментарий может содержать спойлер.", "У комментария слишком низкий рейтинг.".
- **ReportFragment / dialog_report / ReportBottom fragments**: report form with reason selection + description (min/max 400 chars: `error_invalid_report_message_too_long` "Описание жалобы слишком длинное, максимум 400 символов"), toast "Спасибо! Жалоба отправлена.".
- **ArticleSuggestionsFragment** ("Предложить запись" / "Опубликовать запись"), **ArticleRepostsFragment** ("Репосты"), **ArticleVotesFragment** ("Оценки"), **ArticlePreviewFragment**.

### 4.16 Загрузки (Downloads) — `DownloadsFragment`, `fragment_downloads.xml`, `DownloadsReleaseFragment`
- Main: AppBar back + title **Загрузки** (`downloads_title`) + settings icon (cd "Настройки загрузок") → `DownloadsPreferenceFragment`. Epoxy list (`DownloadsUiController`): device info card, storage notice, release groups (`item_downloads_release`: poster, title, meta, types row with `ic_mic`), expandable groups (`item_downloads_group`: poster, title, meta, `cancel_unfinished` X, arrow), episode rows (`item_downloads_episode`: title, status text — Скачано / В очереди на загрузку / Загрузка на паузе, N%% / Не скачалась, watched check, quality mark, action ring/icon). Swipe/menus: pause/resume/delete/cancel; dialogs: "Отменить нескачанные?", "Удалить все видео?", "Удалить скачанные серии?" / "Удалить скачанные (N)".
- **DownloadsReleaseFragment** (`fragment_downloads_release.xml`): per-release downloaded episodes, floating back + more; sections by source/quality; "Скачанные видео" header; offline playback; delete watched ("Удалить просмотренные?"), delete source ("С устройства будут удалены скачанные видео …"), storage info ("Папка приложения" / "Папка «Загрузки»").
- Header downloads icon shows circular progress while queue active (`HeaderDownloadsButton` / `DownloadsProgressIcon`).
- Downloads settings XML (`preference_downloads.xml`) listed in §4.13.

### 4.17 Прочие экраны
- **Обновление** (`UpdateActivity`, `activity_update.xml`): forced/optional update with "Доступно обновление" / "Требуется обновление" ("Версия приложения устарела и больше не поддерживается. Пожалуйста, выполните обновление."), download progress and install; `UpdateBannerView` above bottom bar; header update capsule.
- **Рекомендации** (`fragment_recommendation.xml`): AppBar back + "Рекомендации"; swipe refresh + list of recommended releases (`item_recommended`).
- **Смотрят сейчас** (`fragment_watching.xml`): back + "Смотрят сейчас"; Epoxy list/grid of releases with watchers.
- **Связанные релизы** (`fragment_related.xml`): back + "Связанные релизы"; timeline list (`item_related` with `TimelineRailView`, year, category, status, episodes, rating, description).
- **Релиз → Онлайн просмотр** (`fragment_streaming_platform.xml`): streaming platform buttons (Кинопоиск, Okko, и т.п. external links) & "third party disabled" hint dialog.
- **Комментарии недели** / **Обсуждаемое** from Discover open comment targets in `CommentsFragment`/release.
- **QR confirm** (already §4.14) accessible from deep link.
- **Достижения (achievement claim)**: deep link `/achievement` triggers claim flow after start (`ACHIEVEMENT_CLAIM_CODE_VALUE`).
- **App icon change** (`dialog_app_icon.xml`): preview, "Иконка «%s»", "Поставить её вместо нынешней?", optional hint "Сменить можно в настройках, в разделе «%1$s».", buttons **Позже** / **Установить**; toasts "Иконка будет изменена. Это может занять несколько секунд.", "Иконка приложения изменена", "Эта иконка уже стоит.", "Этой иконки нет в вашей версии. Обновите приложение.".
- **Splash** (`activity_start.xml`): centered Lottie `@raw/logo` 137×137dp (looping), `loading_container` shimmer `loadingText` (16sp, `roboto_medium`, secondaryTextColor) cycling `array/loading_texts` (fandom jokes: "Посвящаем свои сердца…", "Ищем свой гримуар…", "Высвобождаем банкай…", "Применяем силу Гиасса…", "Осваиваем Дыхание Солнца…", "Строим Царство науки…", "Синхронизируемся на 400%…", "Превосходим свой предел…" … 36 items) ending with **Почти готово…**; `skip` button **Пропустить и запустить** (outlined, bottom, appears after timeout, gone by default); `versionText` "Версия 11.2" (12sp, tertiaryTextColor, alpha 0.5) bottom center; `windowBackground` = `@drawable/splash` (screen_background + centered `logo_splash` bitmap, day & night variants).

---

## 5. Icon / splash assets (exact paths under `tools/apktool_out/res/`)

### App icons
| Purpose | Files |
|---|---|
| Adaptive icon descriptors (API 26+) | `mipmap-anydpi-v26/ic_launcher.xml` (bg `@color/ic_launcher_night_background` `#212121`, fg `@drawable/ic_launcher_night_foreground`, monochrome `@drawable/ic_launcher_night_monochrome`); `ic_launcher_classic.xml` (bg `#FFFFFF`); `ic_launcher_dream.xml` (bg `@mipmap/ic_launcher_dream_background`); `ic_launcher_rime.xml` (bg `@mipmap/ic_launcher_rime_background`) |
| Legacy raster icons (48/72/96/144/192 px; mdpi→xxxhdpi) | `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`, `ic_launcher_classic.png`, `ic_launcher_dream.png`, `ic_launcher_rime.png` (+ `ic_launcher_dream_background.png`, `ic_launcher_rime_background.png` at 108/162/216/324/432 px) |
| Foreground vectors (108dp adaptive, viewport 108×108, inset safe zone) | `drawable/ic_launcher_night_foreground.xml` (main, dark bg variant), `drawable/ic_launcher_classic_foreground.xml` (white bg), `drawable/ic_launcher_dream_foreground.xml`, `drawable/ic_launcher_rime_foreground.xml` (+ matching `ic_launcher_*_monochrome.xml` for themed icons) |
| TV banner | `mipmap-xhdpi/ic_banner.png` (320×180) |
| Brand logo vector (512×512 viewport, 200dp default, 3 gradient paths via `$logo__0..2.xml`) | `drawable/logo.xml` + `drawable-night/logo.xml` (dark-mode tinted variant; same path data, `$logo__*.xml` refs), `drawable/logo_new.xml` (+ `$logo_new__*.xml`), `drawable/logo_monochrome.xml` (single-color 48dp, used for QR sign-in), `drawable/logo_vkid.xml` |
| Splash logo bitmaps (density buckets) | `drawable-mdpi/logo_splash.png` 100×107; `drawable-hdpi/logo_splash.png` 150×160; `drawable-xhdpi/logo_splash.png` 200×213; `drawable-xxhdpi/logo_splash.png` 300×320; `drawable-xxxhdpi/logo_splash.png` 400×427; night variants: `drawable-night-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/logo_splash.png` (same sizes, 35 KB at xxxhdpi) |
| Splash drawable | `drawable/splash.xml` (layer-list: `@color/screen_background` + centered `@drawable/logo_splash`), `drawable-night/logo_splash_anim.xml` + `$logo_splash_anim__*.xml` (animated vector) |
| Splash Lottie | `raw/logo.json` (5.1 KB; StartActivity logo animation, 137dp), plus `raw/sticker_1.json`, `sticker_2.json`, `sticker_4.json` … `sticker_8.json`, `raw/ic_cat.json`, `raw/ic_pencil.json`, `raw/icon_audio.json`, `raw/icon_clock.json`, `raw/icon_comment.json`, `raw/release_comments_discussion.json`, `raw/pulse_green.json`, `raw/ic_photo_gallery.json` |
| Nav / action icons (vectors, 24dp, tinted) | `drawable/ic_home.xml`, `ic_home_filled.xml`, `ic_discover.xml`, `ic_discover_filled.xml`, `ic_bookmarks.xml`, `ic_bookmarks_filled.xml`, `ic_feed.xml`, `ic_feed_filled.xml`, `ic_profile.xml`, `ic_profile_filled.xml`, `ic_bell.xml`, `ic_bell_filled.xml`, `ic_search.xml`, `ic_search_alt.xml`, `ic_settings.xml`, `ic_tab_settings.xml`, `ic_download.xml`, `ic_play.xml`, `ic_close.xml`, `ic_more.xml`, `ic_back.xml`, `ic_tune.xml`, `ic_voice.xml`; selectors `drawable/nav_home.xml`, `nav_discover.xml`, `nav_bookmarks.xml`, `nav_feed.xml`, `nav_profile.xml`, `nav_notifications.xml` |
| Player icons | `drawable/ic_player_*.xml` (back, play, pause, next, previous, lock, unlock, sheet_close, rewind_fast, picture_in_picture, resize_stretch, enhancement, etc.), `ic_player_back`; controls in `layout/playback_control.xml` |
| Brand/social/misc ping | `ic_vk.xml`, `ic_telegram.xml`, `ic_google.xml`, `ic_yandex.xml`, `ic_qr_code.xml`, `ic_email.xml`, `ic_online.xml`, `ic_verified.xml`, `ic_star_rate.xml`, `star_border.xml`, `ic_favorite.xml`, `ic_favorite_border.xml`, `ic_shuffle.xml`, `ic_crown.xml`, `ic_collection*.xml`, `ic_pin*.xml`, `ic_editor_*.xml`, illustration `anixa_ghost` (`drawable-*/anixa_ghost*.png`), `anixa_like` |
| Fonts | `font/roboto_medium.ttf`, `font/roboto_black.ttf`, `font/roboto_medium_numbers.ttf`, `font/proxima_nova_bold.otf`, `font/product_sans_medium.ttf`, `font/ytsans_medium.otf` (+ `font/product_sans.xml`, `roboto_light.xml`, `varela_round.xml`) |

**Best assets for iOS reuse**
1. **App icon**: `mipmap-xxxhdpi/ic_launcher*.png` (192×192) are ready 1:1 for quick export, but for a 1024×1024 iOS icon render from `drawable/ic_launcher_night_foreground.xml` (or `_classic_/dream_/rime_`) over its background vector/color, or composite the adaptive icon (108dp, foreground viewport 108×108 with 66dp safe circle) in a vector tool. The primary brand mark is the 3-path `drawable/logo.xml` (512×512 viewport), suitable for SVG/PDF export.
2. **Splash**: `drawable-xxxhdpi/logo_splash.png` (400×427, light / night) or `raw/logo.json` (Lottie, can be exported to JSON→SwiftUI Lottie or recreated); splash background = `screen_background` (`#FFFFFF` / `#121212`).
3. **Icons**: `drawable/ic_*.xml` are 24dp vector drawables → export to PDF/SF Symbols (back, close, more, search, play, download, settings, notifications, home/discover/bookmarks/feed/profile pairs, etc.). Tint runtime per theme tokens above.

---

## 6. Key Russian strings (curated from `res/values/strings.xml`)

### Навигация и разделы

| Ключ | Русский текст |
|---|---|
| `home` | Главная |
| `discover` | Обзор |
| `bookmarks` | Закладки |
| `feed` | Лента |
| `search` | Поиск |
| `notifications` | Уведомления |
| `profile` | Профиль |
| `settings` | Настройки |
| `schedule` | Расписание |
| `filter` | Фильтр |
| `collections` | Коллекции |
| `title_collections_my` | Мои коллекции |
| `title_profile_lists` | Списки просмотра |
| `profile_badges` | Значки |
| `downloads_title` | Загрузки |
| `title_related` | Связанные релизы |

### Вкладки

| Ключ | Русский текст |
|---|---|
| `my_custom_filter_tab` | Моя вкладка |
| `tab_title_anime` | Аниме |
| `tab_title_donghua` | Дунхуа |
| `tab_title_actual` | Последнее |
| `tab_title_ongoing` | Онгоинги |
| `tab_title_upcoming` | Анонсы |
| `tab_title_finished` | Завершенные |
| `tab_title_movies` | Фильмы |
| `tab_title_ova` | OVA |
| `tab_title_collections` | Коллекции |
| `tab_title_history` | История |
| `tab_title_favourites` | Избранное |
| `tab_title_watching` | Смотрю |
| `tab_title_plans` | В планах |
| `tab_title_completed` | Просмотрено |
| `tab_title_hold_on` | Отложено |
| `tab_title_dropped` | Брошено |
| `feed_my_title` | Моя лента |
| `feed_latest_title` | Свежее |
| `own_channels` | Управляемые |
| `tab_title_releases` | К релизам |
| `tab_title_articles` | К записям |
| `tab_title_collection` | К коллекциям |

### Главная / Обзор / Лента

| Ключ | Русский текст |
|---|---|
| `home_continue_watching_title` | Продолжить просмотр |
| `label_recommendations` | Рекомендации |
| `label_watching_now` | Смотрят сейчас |
| `label_discussed_today` | Обсуждаемое сегодня |
| `collections_week` | Коллекции недели |
| `comments_week` | Комментарии недели |
| `fab_create_article` | Написать |
| `create_channel` | Создать |
| `new_articles` | Новые записи |

### Релиз и действия

| Ключ | Русский текст |
|---|---|
| `release_watch` | Смотреть |
| `watch_online` | Онлайн просмотр |
| `release_tile_list` | В список |
| `add_to_favorite` | Добавить в избранное |
| `release_tile_subscribe` | Подписка |
| `release_tile_collection` | В коллекцию |
| `text_share` | Поделиться |
| `copy_link` | Скопировать ссылку |
| `add_shortcut` | На главный экран |
| `report` | Пожаловаться |
| `release_more_random` | Ещё случайный релиз |
| `release_section_ratings` | Оценки и списки |
| `release_section_details` | Подробности |
| `release_detail_country` | Страна |
| `release_detail_schedule` | Выход |
| `release_detail_genres` | Жанры |
| `watching_time_full` | Просмотрено целиком |
| `empty_suggestion_favorites` | Добавляй понравившиеся аниме в избранное, чтобы не потерять |
| `empty_suggestion_watching` | Добавляй аниме, которые ты сейчас смотришь, в категорию «Смотрю» |
| `empty_suggestion_plans` | Добавляй запланированные аниме в категорию «В планах» |

### Общие кнопки

| Ключ | Русский текст |
|---|---|
| `yes` | Да |
| `no` | Нет |
| `ok` | Ок |
| `cancel` | Отмена |
| `confirm` | Подтвердить |
| `back` | Назад |
| `close` | Закрыть |
| `apply` | Применить |
| `reset` | Сброс |
| `create` | Создать |
| `save` | Сохранить |
| `delete` | Удалить |
| `edit` | Редактировать |
| `later` | Позже |
| `send` | Отправить |
| `skip` | Пропустить |
| `log_in` | Авторизация |
| `write_comment` | Написать |

### Плеер

| Ключ | Русский текст |
|---|---|
| `player_close` | Выйти из плеера |
| `title_choose_player` | Выберите плеер |
| `title_choose_quality` | Выберите качество |
| `title_choose_source` | Выберите источник |
| `title_choose_variant` | Выберите вариант |
| `player_quality_title` | Качество |
| `player_speed_title` | Скорость |
| `player_enhancement_title` | Улучшение |
| `player_resize_mode` | Масштаб |
| `player_picture_in_picture` | Картинка в картинке |
| `player_lock` | Заблокировать панель |
| `player_unlock` | Разблокировать панель |
| `player_skip_segment_opening` | Пропустить опенинг |
| `player_skip_segment_ending` | Пропустить эндинг |
| `quality_max_available` | Максимально доступное |
| `quality_ultra_high` | 1080p |
| `quality_4k` | 2160p |
| `player_always_ask` | Спрашивать всегда |
| `player_exit_hint` | Нажмите «Назад» ещё раз, чтобы выйти |

### Авторизация и согласия

| Ключ | Русский текст |
|---|---|
| `auth_welcome_back` | С возвращением |
| `auth_sign_in_with` | Войти с помощью |
| `auth_sign_up_with` | Регистрация с помощью |
| `auth_no_account` | Нет профиля? |
| `auth_has_account` | Уже есть профиль? |
| `auth_forgot_password_question` | Забыли пароль? |
| `auth_email_or_nickname` | Почта или никнейм |
| `password` | Пароль |
| `email` | Email |
| `login` | Никнейм |
| `qr_sign_in_title` | Вход с телефона |
| `qr_sign_in_action` | QR-код с телефона |
| `qr_sign_in_other_methods` | Другие способы входа |
| `qr_sign_in_confirm_heading` | Войти на другом устройстве? |
| `qr_sign_in_confirm_action` | Разрешить вход |
| `qr_sign_in_confirm_decline` | Отклонить |
| `create_profile` | Создать профиль |
| `auth_verify_email` | Подтвердите почту |
| `auth_terms_and_privacy` | Регистрируясь или продолжая использовать приложение, вы принимаете условия Пользовательского соглашения и подтверждаете, что ознакомлены с Политикой конфиденциальности. |
| `auth_registration_terms_consent` | Я принимаю Пользовательское соглашение и даю Согласие на обработку персональных данных согласно Политике конфиденциальности. |
| `auth_registration_dissemination_consent` | Я даю Согласие на обработку персональных данных, разрешенных субъектом персональных данных для распространения. |
| `auth_consent_link_dialog_accept` | Подтверждаю |
| `auth_consent_link_dialog_decline` | Отказаться |
| `need_auth_title` | Еще не с нами?! |
| `need_auth_desc` | Войдите или создайте профиль, чтобы открыть для себя весь функционал приложения! |

### Коллекции

| Ключ | Русский текст |
|---|---|
| `collection_create` | Создать коллекцию |
| `title_collection_create` | Создание коллекции |
| `title_collection_edit` | Редактирование коллекции |
| `collection_titles` | Релизы |
| `collection_random` | Случайный релиз |
| `collection_private` | Приватная |
| `collection_delete` | Удалить коллекцию |
| `collection_title_helper` | От 10 до 60 символов |
| `collection_cover_hint` | JPG или PNG, 16:9 |
| `collection_picker_title` | Добавить в коллекцию |

### Настройки

| Ключ | Русский текст |
|---|---|
| `night_mode` | Тёмная тема |
| `night_mode_deep_black` | Глубокий чёрный |
| `pref_notifications` | Уведомления |
| `pref_playback` | Воспроизведение |
| `pref_appearance` | Внешний вид |
| `pref_data_management` | Данные и память |
| `pref_ad_management` | Реклама |
| `pref_additional` | Дополнительно |
| `pref_help` | Помощь |
| `pref_community_rules` | Правила сообщества |
| `pref_check_updates` | Проверить обновления |
| `pref_report_bug` | Сообщить об ошибке |
| `profile_settings` | Редактировать профиль |
| `app_icon_title` | Иконка приложения |
| `home_default_page` | Вкладка на главной по умолчанию |
| `view_type` | Вид отображения релизов |
| `title_logout` | Выход |
| `account_deletion_title` | Удаление аккаунта |

### Ошибки и пустые состояния

| Ключ | Русский текст |
|---|---|
| `error` | Ошибка |
| `something_went_wrong` | Что-то пошло не так, попробуйте позже |
| `oh_something_went_wrong` | Ой, что-то не так… |
| `empty` | Ой, а тут ничего нет! |
| `empty_notification` | Нет уведомлений |
| `no_results_for_query` | По Вашему запросу ничего не найдено |
| `global_search` | Искать в глобальном поиске |
| `notification_disabled` | Включите уведомления |
| `push_disabled` | Push-уведомления отключены |
| `btn_open_settings` | Открыть настройки |
| `title_page_not_found` | Страница не найдена |
| `desc_page_not_found` | Возможно, она была удалена и больше недоступна |
| `btn_go_back` | Вернуться назад |
| `btn_remove_from_bookmarks` | Удалить из закладок |
| `error_no_sources` | Доступных источников просмотра не найдено. Вернитесь назад и выберите другой вариант просмотра. |
| `adult_title` | Возрастное ограничение |
| `adult_desc` | Для просмотра подтвердите, что Вам уже исполнилось 18 лет |
| `btn_yes_over_18` | Да, мне есть 18 |
| `age_rating_confirm_info` | После ответа «Да, мне есть 18» это предупреждение больше не появится. |
| `error_vote_banned` | Вы не можете голосовать, поскольку ваш аккаунт заблокирован |
| `error_email_already_taken` | Email уже занят |
| `error_login_already_taken` | Никнейм уже занят |
| `error_password_invalid` | Пароль слишком короткий |
| `error_code_invalid` | Неверный код. |


---

## 7. Adult / 18+ gating, legal consent, first-run flows

### 7.1 First-run / cold start (`StartActivity` + `StartPresenter`)
1. `StartActivity` is the launcher; window shows `@drawable/splash`; layout shows looping Lottie `raw/logo` (137dp), shimmer loading text cycling fandom phrases, version text **Версия 11.2**, and (initially hidden) **Пропустить и запустить** button.
2. Presenter performs startup network work with fallback URLs (`UrlToActualize` list, latency-based selection via `SingleAmb` — API host availability), checks session (`AuthRepository`) and update info. On result:
   - **update required** → `UpdateActivity` ("Требуется обновление" / "Доступно обновление"); optional update shown in header capsule / `UpdateBannerView`.
   - **no session** → `onAuth()` → if launch intent was `/sign-in/qr`, stores `PendingQrSignIn` (deep link) then starts `AuthActivity` (clears task) — user can sign in OR tap **Пропустить** to enter `MainActivity` as guest.
   - **session ok / guest** → `onMain(apiUrl, timeOffset)` → `MainActivity` with deep-link data (`DEEPLINK_VALUE` extras), selecting the appropriate tab/fragment (release, collection, profile, channel, article, filter, achievement, QR confirm, app-icon, etc.).
3. No multi-page onboarding / tutorial carousel exists. The only "onboarding-like" items are: feature/update dialogs, hint cards shown inline on Home custom tab (`dialog_custom_filter_hint`, `item_custom_filter_hint`/`big`), episodes hint, schedule hint, search/feed hints, and a "subscribe to Telegram" prompt (`onShowSubscribeTg` → `dialog_subscribe_tg.xml`) triggered periodically (after first day then weekly; skip via prefs).
4. Permissions in manifest: INTERNET, network/wifi state, storage read/write, POST_NOTIFICATIONS, FOREGROUND_SERVICE(_DATA_SYNC), VIBRATE, RECEIVE_BOOT_COMPLETED, WAKE_LOCK, REQUEST_INSTALL_PACKAGES, INSTALL_SHORTCUT, AD_ID/ads services; runtime prompts appear contextually (notifications via `NotificationsPermission`, storage for downloads, install-unknown-sources for AnixPlayer/updater, mic for voice search) with rationale dialogs (`dialog_permission_denied.xml`, `desc_permission_denied_manual`).

### 7.2 18+ / adult content gating (`ReleaseFragment`, `include_adult_waring.xml`)
- When a release has age rating 18+ (`ReleaseFragment` maps age-rating ids to `0+`, `6+`, `12+`, `16+`, `18+`; `MPAA_AGE_RATING_18`), `ReleaseFragment` inflates the `adult_warning` ViewStub **inline full-screen** over the release page (status bar scrim):
  - Lottie animation (`adult_warning_animation_view`), title **Возрастное ограничение** (`adult_title`), description **Для просмотра подтвердите, что Вам уже исполнилось 18 лет** (`adult_desc`), buttons **Назад** (`adultBack`) and **Да, мне есть 18** (`adultConfirm`, `btn_yes_over_18`), footnote **После ответа «Да, мне есть 18» это предупреждение больше не появится.** (`age_rating_confirm_info`).
  - `adultConfirm` writes a global boolean pref (age-confirmed = true), hides the overlay and reveals the release; on later visits the fragment skips the warning when that pref is true (implementation checks `ageRating == 5 && !pref`). `adultBack` (and system back, which is intercepted while the overlay is visible) pops the screen without viewing.
  - The age rating badge in hero/age info has an info dialog (`age_rating_info`: MPPA mapping 0+→G, 6+→PG, 16+→PG-13, 18+→R/NC-17; disclaimer that values come from open sources).
- Related: `search_video_desc` / `search_video_confirm_desc` confirmation ("Искать непроверенные источники с видео в свободном доступе в сети Интернет для ознакомления? …", buttons **Да, искать** (`search_video`) / **Отказаться** (`search_video_no`)); `dialog_kodik_ad_disclaimer.xml`; download and Torlook disclaimers (`on_download_episode_disclaimer`, `on_episode_disclaimer`, `on_torlook_disclaimer`).

### 7.3 Legal consent (registration / auth)
- `SignInFragment` and `SignUpHubFragment` always show `terms_text` = `auth_terms_and_privacy`: **"Регистрируясь или продолжая использовать приложение, вы принимаете условия Пользовательского соглашения и подтверждаете, что ознакомлены с Политикой конфиденциальности."** with clickable links (open legal docs in browser/Custom Tab).
- **Email sign-up** requires two explicit checkboxes before enabling **Создать профиль**:
  1. `auth_registration_terms_consent`: **"Я принимаю Пользовательское соглашение и даю Согласие на обработку персональных данных согласно Политике конфиденциальности."**
  2. `auth_registration_dissemination_consent`: **"Я даю Согласие на обработку персональных данных, разрешенных субъектом персональных данных для распространения."**
  - If not both checked, inline error `auth_registration_consents_required`: **"Чтобы создать профиль, примите пользовательское соглашение и дайте согласия выше."**
  - Tapping a link inside the consent text opens `AuthLegalConsentUtilsKt` dialog: title **Подтвердите согласие** (`auth_consent_link_dialog_title`), buttons **Подтверждаю** (`auth_consent_link_dialog_accept`) / **Отказаться** (`auth_consent_link_dialog_decline`); acceptance is required to open the doc link.
  - Social sign-up (Yandex/VK/Telegram/Google) → `SignUpWith*Fragment` with "Почти готово" / "Осталось придумать никнейм и указать почту" and the same consent checkboxes before account creation.
- `AuthActivity` side effects: handles Telegram callback host, Google Sign-In (`default_web_client_id`), Yandex/VK SDK callbacks; on `auth_*_already_bound` / `*_not_bound` / `*_login_failed` shows dialog/toast.
- No separate "age confirmation at registration"; the 18+ gate is global per app-install (first 18+ release triggers it, §7.2). The only extra consent surface beyond registration is `auth_consent_link_dialog`, plus `dialog_need_auth` for unauthenticated actions.

### 7.4 Auth-required gates
- Tabs/screens requiring login render `NeedAuthFragment` ("Еще не с нами?!", "Войдите или создайте профиль, чтобы открыть для себя весь функционал приложения!", **Авторизация**) — e.g. Feed tab "Моя лента" when guest; `NeedAuthFragment` is also the FragNav root at index 4 used for auth-only slots.
- Contextual action prompts (vote, favorite, comment, subscribe, open profile, QR confirm) call `dialog_need_auth.xml` with **Позже** / **Авторизация**.

---

## 8. Implementation notes for SwiftUI (derived)
- Single `TabView`-like custom floating pill tab bar (4 tabs + search action circle) with blur backdrop; header toolbar is shared per-tab and collapsible. Use `NavigationStack` per tab + overlay header/search; fragments with `HidesBottomNavigation` (release, profile, episodes, search, settings, notifications, collections, etc.) hide the tab bar on push.
- Model every screen as a `ScrollView` with a section enum + reusable cards (release grid/list, collection card with stacked covers, comment card, notification row, article block renderer).
- Recreate the theme as `Theme` environment with light/night/deep-black variants using the hex tokens in §2; primary CTA = `#F04E5C` fill with `#FFFFFF` label in light, `#E0E0E0` fill with `#111111` label at night; rounded 20–24pt pill buttons, 28pt sheets/dialogs, 16–24pt cards.
- Fonts: bundle Roboto Medium/Black + YT Sans Medium + Proxima Nova Bold/Product Sans Medium (+ optional Varela Round); fall back to SF Pro where licensing requires.
- Use `raw/logo.json` for splash/brand animation and vector `logo` for in-app brand glyph.

---

*Generated for reimplementation planning; all names/values verified against decoded resources and decompiled sources.*

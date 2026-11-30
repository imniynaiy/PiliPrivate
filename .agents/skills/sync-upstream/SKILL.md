---
name: sync-upstream
description: >-
  Pulls recent upstream PiliPlus commits into main and merges main into the
  private-browsing branch while preserving all PiliPrivate customizations.
  Use this skill whenever the user asks to sync upstream, pull upstream updates,
  update main from PiliPlus, or merge upstream changes into private-browsing.
---

# Sync Upstream into `private-browsing`

Follow this runbook to bring upstream `PiliPlus` changes into `main` and merge them into `private-browsing` without altering `PiliPrivate` functionality.

## 1. Pre-flight Checks

1. Verify a clean working tree (`git status`). Stop and ask the user if uncommitted changes would be overwritten.
2. Ensure the `upstream` remote exists and points to `https://github.com/bggRGjQaUbCoE/PiliPlus.git`:
   ```bash
   git remote get-url upstream || git remote add upstream https://github.com/bggRGjQaUbCoE/PiliPlus.git
   ```

## 2. Fast-Forward `main` from `upstream/main`

1. Switch to `main` and pull with `--ff-only` so `main` stays an exact mirror of upstream:
   ```bash
   git checkout main
   git pull --ff-only upstream main
   ```
   If `--ff-only` fails, stop and report that `main` has diverged from `upstream/main`.

## 3. Merge `main` into `private-browsing`

1. Switch to `private-browsing` and start a non-auto-committing merge so conflicts and upstream API refactors can be inspected before committing:
   ```bash
   git checkout private-browsing
   git merge --no-commit main
   ```
   *(Do **not** cherry-pick individual commits across branches.)*

## 4. Verify & Adapt `PiliPrivate` Invariants

Inspect `git status` and `git diff main` across all overlapping files, ensuring upstream refactors have not broken any of these fork behaviors:

- **Minimal Home & Search**:
  - `lib/pages/home/view.dart`: Centered `searchBar()` + `userAvatar(...)` (`maxWidth: 720`), no recommendation tabs.
  - `lib/pages/search/view.dart`: Search suggestions + `_buildHistory` only, no trending or search recommendations.
- **Navigation & Local Library UI**:
  - `lib/models/common/nav_bar_config.dart`: `NavigationBarType.dynamics` labeled `'收藏'` with bookmark icons.
  - `lib/common/widgets/main_layout.dart` & `lib/pages/main/view.dart`: `reserveBottomNavSpace` enabled on `NavigationBarType.dynamics`; no unread count badge on `_buildIcon`.
  - `lib/pages/dynamics/view.dart`, `lib/pages/dynamics/local_favorites_controller.dart`, `lib/pages/local_library/view.dart`, `lib/pages/fav_detail/widget/fav_video_card.dart`: Three-tab local library (`关注`, `收藏夹`, `合集`), folder picker (`pickLocalFolders`), and `LocalFolderPage`.
- **Local Storage & One-Way Sync**:
  - `lib/main.dart`: `await LocalFavorites.init();` called right after `GStorage.init()`.
  - `lib/models/local_favorite.dart`, `lib/utils/local_favorites.dart`, `lib/utils/local_favorites_sync.dart`: Hive `localLibrary` box, `默认收藏夹` (`local:default`) orphan protection, and paginated additive sync.
- **Local-First Hooks (Offline & Logged-In)**:
  - `lib/pages/common/common_intro_controller.dart`: `FavMixin` opens `pickLocalFolders()` instead of remote `FavHttp`, and `hasFav` tracks `LocalFavorites.isVideoSaved(bvid)` via `LocalFavorites.revision`.
  - `lib/pages/audio/controller.dart`: UGC audio (`isUgc`) uses `pickLocalFolders()`; non-UGC audio uses `_remoteAudioFavorite()`.
  - `lib/pages/video/introduction/ugc/controller.dart` & `lib/pages/member/controller.dart`: Follow/unfollow works logged-out against `LocalFavorites.users` and mirrors remote changes when logged in; `hasFav` refreshes when `onChangeEpisode` changes `bvid`.
  - `lib/pages/episode_panel/view.dart` & `lib/pages/fav_detail/controller.dart`: Season (`series`) and folder (`folders`) subscriptions work logged-out against `LocalFavorites` and mirror remote changes when logged in.

## 5. Validate & Commit

1. Check for leftover conflict markers or whitespace errors:
   ```bash
   git diff --check
   ```
2. If the Flutter SDK is available in the environment, run:
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```
   If Flutter is not installed in the current environment, manually audit every modified file's imports and upstream call-site signatures, and remind the user to run `flutter analyze && flutter test` locally before pushing.
3. Stage the resolved files and commit the merge (`Merge main into private-browsing`). Do **not** push to `origin` unless explicitly requested by the user.


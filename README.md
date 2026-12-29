<p align="center">
  <img src="assets/icon/payback_icon.png" width="96" height="96" alt="PayBack icon" />
</p>

<h1 align="center">PayBack</h1>

<p align="center">
  Offline-first Flutter app for fronting group purchases and tracking who has paid you back.
</p>

---

Built for the common case where one person pays for the whole group (cinema tickets, dinner, concert passes, roadtrip fuel) and friends pay back days or weeks later. Everything is stored locally in SQLite with no accounts or cloud sync required.

## What it does

- **Dashboard**: Total owed to you, amount collected, overall recovery progress, overdue alerts, and quick FIFO settle actions.
- **Flexible splits**: Split purchases by **Equal**, **Exact amounts**, **Shares/Units** (e.g. someone took two tickets), or **Itemized** receipt lines. Toggle whether to include your own share as already covered.
- **Cent-accurate accounting**: All amounts are stored as integer minor units (grosze/cents) with deterministic remainder distribution so splits always add up to the exact total.
- **Partial payments & FIFO settlement**: Mark individual shares paid (with undo), record partial payments tagged by method (BLIK, bank transfer, Revolut, cash, card), or record a single lump transfer on a friend's profile and apply it oldest-first across their unpaid items.
- **Friends & Squads**: Per-friend profiles with open balances, payment history, average payback speed, and reusable friend groups (e.g. *Cinema Crew*) for one-tap purchase splitting.
- **Chat reminders**: Generate, preview, copy, or share a formatted summary of what a friend owes you—optionally appending your saved BLIK/IBAN/Revolut details.
- **Insights**: Overall recovery ring, 6-month fronted vs. collected chart, category breakdown, and payback speed ranking.
- **Local backup**: Export, share, or restore your full database via validated JSON backups.
- **Adaptive UI**: Light/dark Material 3 theme, edge-to-edge system chrome, and automatic `NavigationRail` layout on unfolded foldables and tablets (`>= 680dp`).

## Stack

- **Flutter** (Android & iOS, `dev.ketr4x.payback`)
- **State management**: `flutter_riverpod`
- **Database**: `drift` + `sqlite3` (reactive SQLite with foreign-key cascades)
- **Routing**: `go_router` (`StatefulShellRoute`)
- **Charts**: `fl_chart`

## Project layout

```text
assets/
  icon/                   # 1024x1024 master launcher icon
lib/
  main.dart               # Entrypoint & edge-to-edge system chrome
  app/                    # MaterialApp, light/dark themes, GoRouter shell
  core/
    constants/            # Categories, currencies, payment methods, palette
    utils/                # Money formatting, split engine, reminders, dates
  data/
    database/             # Drift tables, AppDatabase & generated code
    models/               # Domain & aggregate view models
    repositories/         # PaybackRepository (CRUD, FIFO settle, JSON backup, demo seeder)
  providers/              # Riverpod stream & computed providers
  shared/widgets/         # Reusable cards, avatars, progress bars, payment & friend sheets
  features/
    home/                 # Dashboard & overdue spotlight
    purchases/            # List, detail view, and 4-mode split editor
    friends/              # Friends directory & per-friend profile
    squads/               # Saved friend groups
    insights/             # Recovery ring, cashflow chart & leaderboard
    settings/             # Theme, currency, payment details & backup/restore
test/
  split_calculator_test.dart
  repository_test.dart
  widget_test.dart
```

## Running locally

Requires Flutter 3.47+ (Dart 3.14+).

```bash
flutter pub get
dart run build_runner build
flutter run
```

To try the app with sample friends, squads, and outings, tap **Load Demo Data** on the home screen or in **Settings**.

## Testing & checks

```bash
flutter analyze
flutter test
```

## Building an Android APK

```bash
flutter build apk --debug
# or
flutter build apk --release
```

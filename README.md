# Wallet Wise Money Manager

An Android app that shows all your money in one place: bank accounts, savings, cash, digital wallets, credit cards and debit cards. No ads and no sign-up, and it works without internet.

**[Download the latest version](https://github.com/hasanawas/MoneyManager-/raw/download/wallet-wise.apk)** on your phone and open it to install.

**[Try it in your browser](https://hasanawas.github.io/MoneyManager-/)** with made-up data. The preview saves nothing.

## What it does

- Any number of accounts, with your own account types and colours
- Expenses, income, and transfers with fees
- Credit cards: limit, statement, what is due and when
- Debit cards that spend from their bank account, so nothing is counted twice
- Your own categories and subcategories
- Activity a month at a time, with what you earned and spent
- Graphs and short facts on the home page and in Reports
- Budgets, savings goals, and transactions that repeat by themselves
- Money lent and borrowed, paid back in parts
- Reminders before cards, bills and loans are due, and when a budget runs low
- Import from Excel (.xlsx) or CSV files, with a preview, duplicate check and undo
- Your own reports by date, account and category, shared as PDF or spreadsheet
- Files laid out your way: choose columns, dates, grouping, colors and a logo, and share them as PDF, Excel, Word or CSV
- A home screen you arrange, five accent colours, light and dark mode, and months that start on your payday
- Encrypted backup files, protected by a password you choose

## Privacy

The database is encrypted with a key held in the phone's secure storage. Reminders are made on the phone. Data leaves the phone only when you share a backup, report or export yourself, or turn on the optional Google backup, which saves password-encrypted copies in a hidden folder in your own Google Drive ([how to set it up](docs/google-backup.md)). The app uses the internet for nothing else. Read the full [privacy policy](PRIVACY.md).

## Building it

Install Flutter 3.50.4, then run `flutter pub get`, `flutter test` and `flutter run`.

Set `SHOTS=/some/folder` when running the tests to save a picture of every screen.

Each push to `main` runs the tests, builds the signed app and publishes it under [Releases](https://github.com/hasanawas/MoneyManager-/releases). That needs two repository secrets: `SIGNING_KEYSTORE_BASE64` and `SIGNING_PASSWORD`. Updates only install over a version signed with the same key, so keep a copy of it.

When a merge to `main` raises the version in `pubspec.yaml`, the **Release to Closed testing** workflow releases it to closed testing on Google Play. See [the setup and how to use it](docs/google-play-pipeline.md).

## Known limits

- One currency at a time.
- In PDFs, text in Sinhala, Tamil, Arabic or emoji is drawn as a picture, so it can't be selected or searched.

Figtree is used under the SIL Open Font License, in `assets/fonts/OFL.txt`.

# Releasing to closed testing on Google Play

The [Release to Closed testing workflow](../.github/workflows/release-closed-testing.yml) tests, builds, signs and releases the app to the closed testing track. It never releases to production: the account it uses has no permission to, and the script refuses it.

## Releasing a version

1. In a pull request, raise `version` in `pubspec.yaml`, such as `1.3.0+4` to `1.3.1+5`, and write what's new in `android/play/release-notes.txt` (500 characters at most).
2. Merge it to `main`. If all tests pass, the version goes to closed testing. Google reviews it before testers get it.

Merges that leave the version alone release nothing. To release `main` without a merge, open [the workflow](https://github.com/hasanawas/MoneyManager-/actions/workflows/release-closed-testing.yml), press **Run workflow** and keep the branch on `main`.

The workflow gives every build its own version code, so the number after `+` doesn't matter to Google Play.

Before releasing a version that handles data differently, such as one that adds internet access, update the Data safety form in Play Console.

## Setting it up, once

The app must already exist in Play Console, with one bundle uploaded there by hand.

1. Open the [Google Play Android Developer API](https://console.cloud.google.com/apis/library/androidpublisher.googleapis.com) in your Google Cloud project and press **Enable**. It is free and needs no billing account.
2. Open [Service accounts](https://console.cloud.google.com/iam-admin/serviceaccounts) in the same project. Press **Create service account**, name it `play-release`, and finish without giving it any roles.
3. Open the new account, go to **Keys**, **Add key**, **Create new key**, and choose **JSON**. A file downloads. Anyone who has it can release test versions, so keep it private.
4. In [Play Console](https://play.google.com/console), open **Users and permissions** and invite the service account's email address, which ends in `.iam.gserviceaccount.com`. Under **App permissions**, add Wallet Wise and tick only **View app information (read-only)** and **Release apps to testing tracks**.
5. On [the repository's secrets page](https://github.com/hasanawas/MoneyManager-/settings/secrets/actions), add:

| Secret | Value |
| --- | --- |
| `PLAY_SERVICE_ACCOUNT_JSON` | Everything in the JSON file from step 3 |
| `SIGNING_KEYSTORE_BASE64` | The signing key as base64 text |
| `SIGNING_PASSWORD` | The signing key's password |

The signing key must be the one that signed the bundle uploaded by hand.

It releases to the track Google calls `alpha`, which Play Console shows as "Closed testing - Alpha". For a closed track with another name, add a repository **variable** called `PLAY_TRACK` with that name.

## When it fails

| Message | What to do |
| --- | --- |
| The caller does not have permission | Check step 4. New permissions can take a day or two to work. |
| API has not been used in project, or it is disabled | Do step 1 in the same project as the service account, then wait a few minutes. |
| Package not found | Upload the first bundle by hand in Play Console. |
| Saved as a draft | The app isn't published yet. Open the release in Play Console and send it for review there. |
| Send the changes for review | Open **Publishing overview** in Play Console and send them. |

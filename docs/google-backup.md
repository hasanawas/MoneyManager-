# Setting up Google backup

Google backup works only after the app is registered with Google. It is free, needs no billing account, and is done once by the app's owner. No key or password goes in the code.

1. Open [Google Cloud Console](https://console.cloud.google.com/projectcreate) and create a project called `Wallet Wise`. Skip any offer to add billing.
2. Open the [Google Drive API page](https://console.cloud.google.com/apis/library/drive.googleapis.com) and tap **Enable**.
3. Open [Google Auth Platform](https://console.cloud.google.com/auth/overview) and tap **Get started**. Enter the app name `Wallet Wise Money Manager` and your email, and choose **External**.
4. Under [Data access](https://console.cloud.google.com/auth/scopes), add the scope `https://www.googleapis.com/auth/drive.appdata`. It lets the app see only its own hidden folder.
5. Under [Clients](https://console.cloud.google.com/auth/clients), create a client of type **Android**:
   - Package name: `com.hasanawas.walletwise`
   - SHA-1: `31:F2:1D:B9:86:07:3E:2B:1F:CD:3E:E5:40:60:F6:32:68:41:D2:21`
6. For the Google Play version, create a second **Android** client with the same package name. Take its SHA-1 from Play Console, on the app signing page, under **App signing key certificate**. Google Play signs the app with its own key, so without this step backup fails for everyone who installs from Google Play.
7. Under [Audience](https://console.cloud.google.com/auth/audience), add your own Google account as a test user and try the backup on your phone. When it works, tap **Publish app** so everyone can use it.

While the app is in testing, only the test users can turn backup on, and Google asks them again every 7 days.

Google's permission window may not show the app's name and logo until its brand is verified, which is also free. That uses the app's web page (https://hasanawas.github.io/MoneyManager-/) and privacy policy (https://hasanawas.github.io/MoneyManager-/privacy.html). Backup itself doesn't need it, because this scope isn't a sensitive one.

New clients can take a few minutes to start working. Until then the app says that Google didn't accept the request.

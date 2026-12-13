# Working on Crony

How Crony gets built and released today. Read this before your first change.
Parts of the main README are older than this file (it still talks about Vercel,
Neon and the self-updating APK): where they disagree, this file is right.

## What runs where

| Piece | Where it lives | How it gets updated |
| --- | --- | --- |
| Android app | Google Play, package `in.ramyaventures.crony` | You build a bundle in Actions and upload it to internal testing; Harsh or Manas checks it and promotes it to Production |
| Server and admin page | Ramya Ventures' own server, at https://crony.ramyaventures.in (https://buddy.iimmumbai.in passes requests on to it) | Automatically, from `main`, within about a minute of a merge |
| Website APK | The old copy students installed from the site | Retired: it now shows one screen that sends people to Play. "App release" is switched off on purpose |
| iPhone | Not published | Needs a paid Apple developer account |

## Branches

- **`main`**: the app and the server. Everything starts here.
- **`play-package`**: `main` plus the Play-only differences: package name
  `in.ramyaventures.crony`, minSdk 24, demo mode (a sample student for people
  without an IIM account, used by Play's reviewers), compressed native
  libraries for 16 KB page phones, and the Play bundle workflow with a
  version box. Never merge it into `main`.

Both branches are protected: nobody, including Harsh and Manas, can push to
them directly, force-push or delete them. Every change goes in through a pull
request that Harsh or Manas has approved. A new push to the pull request after
the approval needs a fresh approval.

## Rules that are easy to break

1. **A merge into `main` is live.** The server pulls `main` every minute and
   restarts when `server/` changed. Work on a branch, open a pull request, and
   merge only after Harsh or Manas has approved it. In the pull request, say
   what changed and how you tested it.
2. **Never drop a feature.** Students use things you may not think of. Add or
   move, don't remove, unless it was agreed first.
3. **Leave "App release" switched off.** Turning it on would push a website
   APK, which no one should install any more.
4. **Always run "Play bundle" from `play-package`.** The copy of the workflow on
   `main` is older and builds the wrong package.
5. **Always type the build number.** Left blank, the workflow takes the last
   GitHub release's number, which is behind Play, and Play refuses a number it
   has already seen. Use the last Production version code in Play Console
   plus one.
6. **New data means paperwork first.** If a change sends anything new to the
   server, update the privacy page (`server/public/privacy.html` and the
   in-app privacy text) and the Data safety form in Play Console before the
   release goes out.
7. **Never commit keys.** `.jks`, `google-services.json`, `.env` and service
   account files are already in `.gitignore`. The Firebase config lives in
   the repo's Actions secrets. The signing keys and the admin key live in the
   **`release` environment**: a job can use them only if it says
   `environment: release`, it runs from `main` or `play-package`, and Harsh or
   Manas approves that run. You never need the files.

## Set up your computer

- **Flutter 3.24.5 exactly.** It is what CI uses. Newer Flutter fails on
  `lib/theme.dart` (`CardTheme` was renamed). Download 3.24.5 from the Flutter
  archive into its own folder and put that `bin` first on your `PATH`.
- **Java 17** and the Android SDK (Android Studio installs both).
- **A placeholder `app/android/app/google-services.json`**, because the real
  one is a CI secret. Copy any valid Firebase config with package name
  `in.bharadia.attendance_planner`. A build made with it has no working push
  messages: use it to run on your own phone, never hand it out.

Then, inside `app/`:

```sh
flutter pub get
flutter analyze
flutter test
flutter run            # on a phone or emulator
```

`flutter analyze` must be clean and every test must pass before a merge.
There is no CI on pull requests, so this is the only check.

Don't run `dart format` over the whole of `lib/`: `health.dart`, `menu.dart`,
`too_old_ui.dart` and `update.dart` were never formatted, and reformatting them
buries the real change in the diff. Format only the files you touched.

To try the server locally: `node server/lib/local.js` (see `server/README.md`).

## Releasing an update

1. Make the change on a branch off `main`, run analyze and tests, open a pull
   request into `main`. Once Harsh or Manas approves, merge it. Server changes
   are live a minute later.
2. Bring `play-package` up to date, also through a pull request (rebasing and
   force-pushing it is blocked):

   ```sh
   git fetch origin
   git checkout -b play-sync origin/play-package
   git merge origin/main
   ```

   The usual conflict is in `LoginScreen` (`app/lib/main.dart`): keep both the
   "Trouble signing in?" button and the "No IIM Mumbai account? Try the demo"
   button. Run the tests again, push `play-sync`, open a pull request into
   `play-package` and merge it once it is approved.
3. GitHub, Actions, **Play bundle**, Run workflow, branch **`play-package`**,
   build = last Play version code + 1, version = the new version name (for
   example `0.9.6`). The run waits for Harsh or Manas to approve it (they get
   an email and approve under "Review deployments"). It then checks the
   signer, the package, the permissions and 16 KB pages, and fails if any is
   wrong.
4. Download `crony.aab` from the run's artifacts.
5. Play Console, Crony, Testing, **Internal testing**, Create new release,
   upload the file, write the release notes (en-US), save and roll it out to
   the testers. Tell Harsh or Manas it is there.
6. Harsh or Manas installs it from the testing link, checks it on a phone and
   promotes it to **Production** (India, full rollout). Review usually takes a
   few hours to a day. Managed publishing is off, so it goes live as soon as it
   is approved.

## Everyday admin

The admin page is at https://crony.ramyaventures.in/admin.

- **Mess menu:** Mess menu, Publish a week, Read PDF (or Start from last week
  for a scanned photo), check the grid, Publish. A week disappears from the app
  7 days after its Monday, so post the new one on time.
- **Messages, timetable changes, exams, polls, roles:** each has its own view
  in the sidebar.
- **Feedback:** Ideas from students and Screens used are on the admin page.
  Meal ratings have no view yet (`GET /api/ratings?all=1` while signed in).
  Play reviews are in Play Console.

## Who to ask

- Reviews of pull requests, approving Play bundle runs and promoting a release
  to Production: Harsh or Manas, whoever is free.
- The server, its database and backups: Manas.
- Play Console account, domains, money: Harsh.

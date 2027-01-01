# Recomp Achievements Online

An add-on for Recomp Achievements that puts your score on the community
leaderboard by itself. Every time you save, it sends your leaderboard card
(and your Extra Credit page) if it changed since the last send. No more
copying codes into a form.

Recomp Achievements on its own never goes online. This add-on is the only
part that does, so leave it out if you'd rather keep it that way. Your
achievements, the menu and everything other mods use stay in the main
mod either way.

## Install

1. Install **Recomp Achievements** 2.7.0 or newer.
2. Install this add-on the same way (MODS > Import mod .zip) and enable
   both for the games you play.
3. Save in game. Open START > TROPHIES and press SELECT: the bottom of the
   card says ONLINE: SENT once it's on the board.

## Link it to Discord

Until it's linked, a save's scores belong to the save. To manage them from
Discord (and update them with `/score` too), link it once:

1. Open START > TROPHIES and press SELECT for the leaderboard card.
2. Press **A**. The bottom of the card shows `DISCORD: /link` and a code
   like `ABCD-1234`.
3. Send `/link ABCD-1234` to the leaderboard bot within the hour.
4. Press A again to hide it, and save once if the card says SAVE AFTER
   /link (a brand new save hasn't kept its key yet).

Treat the code like a password: whoever uses it gets the save's scores, so
don't post the card while it's showing. If someone does, press A for a new
code on a linked save and `/link` again: the newest link wins. Each save links on its own, and
Save Sync carries the link to your other devices.

## What it sends

To the leaderboard bot on Cloudflare: the game, trainer name, points,
achievements earned, play time, save ID and check code from the card, the
Extra Credit lines if SEND EXTRA CREDIT is on, and a random key kept in
your save. Cloudflare sees your IP address like any website does. Nothing
is sent to RetroAchievements.

## Badge pictures

**RA BADGES** (on by default) shows RetroAchievements' badge picture for
each achievement in the modern menu, the unlock popup, the pinned tracker
and the second screen, in place of the plain disc and ring. They come from
RetroAchievements' public media server (`media.retroachievements.org`),
the same place emulators get them, one at a time, and are kept with the
save so each one downloads once. Only the picture's number is asked for;
nothing about you or your save is sent. Locked achievements show their
badge dimmed. The classic Game Boy menus keep their own look.

## RetroAchievements (casual)

RetroAchievements lets recomps send casual-mode unlocks. (HeartGold,
SoulSilver, Black and White are still a work in progress, so nothing from
them is sent yet.) **SEND TO RA**
does that with your own RetroAchievements account, using the engine's
POST and User-Agent
([gen1recomp#3188](https://github.com/bryanthaboi/gen1recomp/issues/3188)).

Your password is only ever used once, to get a sign-in token from
RetroAchievements. The add-on keeps that token and drops the password. Set
it up one of these ways, then turn on **SEND TO RA**:

- **RA SIGN IN on the START menu** (easiest). It shows while SEND TO RA is
  on and you aren't signed in. Type your username and password on the
  on-screen keyboard (D-pad and A, touch, or a real keyboard), then START.
  B deletes, SELECT moves between the two fields. The password shows as
  dots.
- **Import a sign-in file.** Download `ra_signin.txt` from the release, fill
  in your username and either your password or a connect token, and in the
  launcher import it under Recomp Achievements Online as
  **RetroAchievements sign-in**. You can import your emulator's own config
  instead: RetroArch's `retroarch.cfg`, or the settings file from
  DuckStation, PCSX2, Dolphin or RAIntegration. Only the username and token
  are read from those.
- **Or type them in the launcher's mod settings** as **RA USERNAME** with
  **RA PASSWORD** or **RA TOKEN**. Use the launcher, not the in-game mod
  menu, which is the naming screen and has no digits.

A connect token is the one an emulator keeps after you sign in there, like
`cheevos_token` in RetroArch. It isn't the Web API key on the
RetroAchievements website, which can't unlock anything.

Once signed in, the token is kept on this device in the add-on's cache
(`mod_cache/recomp_achievements_online/`), never in your save, so it
doesn't follow a synced save to another device. The add-on can't empty a
launcher field or delete an imported file itself, so if a password is
still in one after signing in, the card says RA: CLEAR PASSWORD until you
remove it. If the file is there but has no usable username and password
or token, the card says RA: CHECK FILE.

What's sent:

- The first time, the official achievements already earned in that save,
  each with how long ago it was earned. After that, new ones as you earn
  them while **RA MODE** (in Recomp Achievements' options) is on.
- Only achievements from RetroAchievements' list for the game, and never
  ones earned through a rematch from another mod. Bonus, Extra Credit and
  custom cart achievements stay here.
- Casual mode only, never hardcore. The engine names the mod and version
  in every request (`recomp_achievements_online/<version> (Gen1Recomp
  <version>; <OS>)`), as RetroAchievements asks.
- If RetroAchievements turns the sign-in down, it stops and doesn't try
  the same details again until you change them or use RA SIGN IN.

The card shows how it's going on its last line: RA: SENDING, RA: 2 SENT,
RA: SIGN IN AGAIN and so on.

## Options

In the MODS menu:

- **ONLINE SCORES**: turn sending off without uninstalling.
- **SEND EXTRA CREDIT**: off sends only the main card.
- **LINK CODE ON A**: A on the card gets and shows a `/link` code. On by
  default; off, A closes the card as usual.
- **SEND TO RA**: off by default. Casual unlocks to RetroAchievements, as
  above, signed in with the imported file or **RA USERNAME** and
  **RA TOKEN**.
- **RA BADGES**: on by default. RetroAchievements' badge pictures in the
  menu and popups.

ONLINE: SENT means the bot took it. The board checks it again and updates
within a few minutes. ONLINE: NOT SENT shows why underneath, like SAVE ID
TAKEN when that save ID is already on the board for someone else.

An unofficial fan project, not affiliated with RetroAchievements.
Source and issues: https://github.com/ElvieBlooms/recomp_achievements

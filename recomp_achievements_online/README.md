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

RetroAchievements lets recomps send casual-mode unlocks. **SEND TO RA**
does that with your own RetroAchievements account. It needs Gen1Recomp
0.4.14 or later (which added what it needs,
[gen1recomp#3188](https://github.com/bryanthaboi/gen1recomp/issues/3188));
on an older one the card says RA: NEEDS 0.4.14 and nothing is sent.

To set it up, in the launcher's mod settings for Recomp Achievements Online:

1. Turn on **SEND TO RA**.
2. **RA USERNAME**: your RetroAchievements username.
3. **RA TOKEN**: your connect token. It's the one emulators keep after you
   sign in, for example `cheevos_token` in RetroArch's `retroarch.cfg`. It
   isn't the Web API key on the RetroAchievements website, which can't
   unlock anything.

Type these in the launcher, not the in-game mod menu: the in-game one is
the naming screen, which has no digits. The token is kept in the launcher's
options, the same way RetroArch keeps it, and is shown there, so treat it
like a password. It's never put in your save. A password sign-in isn't
offered, because the engine has no hidden field to type one into yet.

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
- If RetroAchievements turns the token down, it stops and doesn't try the
  same one again until you change it.

The card shows how it's going on its last line: RA: SENDING, RA: 2 SENT,
RA: SIGN IN AGAIN and so on.

## Options

In the MODS menu:

- **ONLINE SCORES**: turn sending off without uninstalling.
- **SEND EXTRA CREDIT**: off sends only the main card.
- **LINK CODE ON A**: A on the card gets and shows a `/link` code. On by
  default; off, A closes the card as usual.
- **SEND TO RA**: off by default. Casual unlocks to RetroAchievements, as
  above, with **RA USERNAME** and **RA TOKEN**.
- **RA BADGES**: on by default. RetroAchievements' badge pictures in the
  menu and popups.

ONLINE: SENT means the bot took it. The board checks it again and updates
within a few minutes. ONLINE: NOT SENT shows why underneath, like SAVE ID
TAKEN when that save ID is already on the board for someone else.

An unofficial fan project, not affiliated with RetroAchievements.
Source and issues: https://github.com/ElvieBlooms/recomp_achievements

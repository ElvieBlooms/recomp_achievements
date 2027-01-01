#!/usr/bin/env python3
# tools/discord_register.py
"""Register the Discord bot's slash commands (run once, and again after changing COMMANDS).

    DISCORD_APP_ID=... DISCORD_BOT_TOKEN=... python3 tools/discord_register.py

Both values come from the Discord developer portal. The bot token is only
used for this one PUT to the application commands endpoint. The bot itself
(discord/worker.js) never needs it, so keep it out of the repo.
--dry-run prints the commands instead of sending them.
"""
# ------------------

import argparse
import json
import os
import sys
import urllib.error
import urllib.request

# Lets the commands work in servers, in DMs with the bot and in other DMs,
# whether the bot was added to a server or installed by the user.
WHERE = {"integration_types": [0, 1], "contexts": [0, 1, 2]}

GAME_CHOICES = [{"name": "Red", "value": "red"}, {"name": "Blue", "value": "blue"},
                {"name": "Yellow", "value": "yellow"}, {"name": "Gold", "value": "gold"},
                {"name": "Silver", "value": "silver"}, {"name": "Crystal", "value": "crystal"},
                {"name": "FireRed", "value": "firered"}, {"name": "LeafGreen", "value": "leafgreen"},
                {"name": "Ruby", "value": "ruby"}, {"name": "Sapphire", "value": "sapphire"},
                {"name": "Emerald", "value": "emerald"},
                {"name": "HeartGold", "value": "heartgold"}, {"name": "SoulSilver", "value": "soulsilver"},
                {"name": "Black", "value": "black"}, {"name": "White", "value": "white"},
                # custom carts with their own list
                {"name": "Pokemon Pink", "value": "pokepink"}]

COMMANDS = [
    dict(WHERE, name="score", type=1,
         description="Put your Recomp Achievements score on the leaderboard",
         options=[
             {"type": 3, "name": "game", "description": "GAME on the card", "required": True,
              "choices": GAME_CHOICES},
             {"type": 3, "name": "name", "description": "TRAINER on the card",
              "required": True, "max_length": 12},
             {"type": 4, "name": "points", "description": "First number after POINTS",
              "required": True, "min_value": 0, "max_value": 9999},
             {"type": 4, "name": "earned", "description": "First number after EARNED",
              "required": True, "min_value": 0, "max_value": 999},
             {"type": 3, "name": "save_id", "description": "SAVE ID on the card",
              "required": True, "min_length": 6, "max_length": 6},
             {"type": 3, "name": "code", "description": "CHECK on the card (XXXX-XXXX)",
              "required": True, "min_length": 8, "max_length": 9},
             {"type": 3, "name": "time", "description": "TIME on the card (H:MM); leave out if there's none",
              "required": False, "max_length": 7},
         ]),
    dict(WHERE, name="leaderboard", type=1,
         description="Link to the Recomp Achievements leaderboard"),
    dict(WHERE, name="check", type=1,
         description="Show the top 3 for a game, or All games for the whole board",
         options=[{"type": 3, "name": "game", "description": "Which game", "required": True,
                   "choices": [{"name": "All games", "value": "all"}] + GAME_CHOICES},
                  {"type": 3, "name": "extra", "required": False, "max_length": 48,
                   "description": "Extra Credit board: all, bonus, or a mod's name from the page"}]),
    dict(WHERE, name="extra", type=1,
         description="Put your Extra Credit score (bonus and mod achievements) on the leaderboard",
         options=[
             {"type": 3, "name": "game", "description": "GAME on the card", "required": True,
              "choices": GAME_CHOICES},
             {"type": 3, "name": "name", "description": "TRAINER on the Extra Credit page",
              "required": True, "max_length": 12},
             {"type": 3, "name": "save_id", "description": "SAVE ID on the page",
              "required": True, "min_length": 6, "max_length": 6},
             {"type": 3, "name": "lines", "required": True, "max_length": 1000,
              "description": "Every line from the page, separated by commas: bonus 3/9 20, naviplay 12/25 85"},
             {"type": 3, "name": "code", "description": "CODE on the page (XXXX-XXXX)",
              "required": True, "min_length": 8, "max_length": 9},
         ]),
    dict(WHERE, name="link", type=1,
         description="Link a save sending from Recomp Achievements Online to your Discord account",
         options=[{"type": 3, "name": "code", "required": True, "max_length": 12,
                   "description": "The code under DISCORD: /link on the card (XXXX-XXXX)"}]),
]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(argv)
    if args.dry_run:
        print(json.dumps(COMMANDS, indent=1))
        return 0
    app_id = os.environ.get("DISCORD_APP_ID", "").strip()
    token = os.environ.get("DISCORD_BOT_TOKEN", "").strip()
    if not app_id or not token:
        print("set DISCORD_APP_ID and DISCORD_BOT_TOKEN", file=sys.stderr)
        return 1
    req = urllib.request.Request(
        f"https://discord.com/api/v10/applications/{app_id}/commands",
        data=json.dumps(COMMANDS).encode(), method="PUT",
        headers={"Authorization": f"Bot {token}", "Content-Type": "application/json",
                 "User-Agent": "recomp-achievements-register (python)"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            names = [c["name"] for c in json.load(r)]
            print("registered:", ", ".join("/" + n for n in names))
    except urllib.error.HTTPError as err:
        print("Discord said", err.code, err.read().decode(errors="replace")[:500], file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

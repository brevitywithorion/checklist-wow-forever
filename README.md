# Checklist

**Know exactly what to do next on every character.**

Checklist gives each of your characters a short "Next 3" plan and a full checklist of goals, from leveling milestones to level 60 progression. Many items tick themselves off as you play.

## Features
- **Next 3 plan:** the three most useful things to do right now, based on your level and progress.
- **Level 60 roadmap:** Mount Hyjal (Top of the Post, The Dying God, The Staff of the Mountain), keys and attunements, Onyxia prep, reputations, dungeons, Legacy goals, professions and more.
- **Auto-ticks:** quest turn-ins, guild membership, reputation and other progress are detected automatically.
- **Gear lane:** pre-raid best-in-slot targets to work toward.
- **Edit any card:** change the title, note or lane on any card, including built-ins, or add your own.
- **Guild sync:** see your guildmates' boards (when they also run Checklist) and suggest cards to each other. They accept or decline every suggestion.
- **Private mode:** turn sharing off per character.

## Commands
- `/checklist`: open or close the window
- `/checklist sync`: share with your guild now
- `/checklist status`: show guild sync status
- `/checklist debug`: print sync messages to chat for troubleshooting

## Notes
Built for WoW Forever. Guild sync only works with guildmates who also have Checklist installed. Feedback and bug reports are welcome in the comments.

## Install
- **CurseForge:** install Checklist from the CurseForge app (WoW Forever) or download it from the [CurseForge project page](https://www.curseforge.com/projects/1842896).
- **Manual:** download the latest zip from [Releases](https://github.com/brevitywithorion/checklist-wow-forever/releases), close WoW, unzip it, and copy the `Checklist` folder into `<WoW install>/_forever_/Interface/AddOns/`. The path should end in `AddOns/Checklist/Checklist.toc`. Start the game and make sure Checklist is ticked in the AddOns list.

## Development
- The addon itself lives in `Checklist/`. Tests are in `spec/` and run with [busted](https://lunarmodules.github.io/busted/) on Lua 5.1:
  ```
  for f in Checklist/*.lua; do luac -p "$f"; done
  busted spec
  ```
- `tools/gen_gear.py` regenerates `Checklist/DataGear.lua` from `research/wowforever-be-preraid-bis.json`.
- Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) (see `.pkgmeta`). Pushing a `vX.Y.Z` tag runs the tests, then packages the addon and uploads it to CurseForge and GitHub Releases. See [RELEASING.md](RELEASING.md).

## License
MIT, see [LICENSE](LICENSE).

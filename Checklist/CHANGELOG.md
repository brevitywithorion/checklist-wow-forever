# Checklist changelog

Checklist is a WoW Forever addon that tracks what to do next on each character, with guild sync and a suggestion inbox.

## v0.1.5 (2026-12-14)
- Fixed: Checklist no longer taints the chat box. Typing in raid or party chat could throw "attempt to perform arithmetic on a secret number value (execution tainted by 'Checklist')".

## v0.1.4 (2026-11-30)
- Unpin a card to tuck it into an Unpinned strip. The card and its progress stay; click it in the strip to pin it back. Unpin is saved for this character only and is not shared with the guild.
- Drag a card up or down its lane to reorder it. A gold line shows where it will land. Right-click for Move up and Move down, or use `/checklist up` and `/checklist down`.
- `/checklist resetorder` puts cards back in the default order (Mount Hyjal first, and so on) and leaves unpinned cards unpinned.

## v0.1.3 (2026-11-30)
- Edit any card: right-click a card and choose Edit card to change its title, note, lane or check mark. Built-in cards also get Reset to default and still tick off automatically.
- New `/checklist debug` command that prints guild sync messages to chat, for troubleshooting.
- New `/checklist status` readout, showing who in your guild is running Checklist.
- Fixed: guildmates whose names show with a server suffix were ignored by guild sync.
- Other guild sync fixes.

## v0.1.2 (2026-11-30)
- Mount Hyjal is now the first thing on the level 60 list, split into three steps in quest order: Top of the Post, The Dying God, and The Staff of the Mountain.
- New level 60 items, pulled from several community "what to do at 60" guides:
  - Train and spend your 51st talent point
  - Dual Spec
  - Spend Tarnished Undermine Reals
  - Blackmaw Hold and Shaper's Terrace dungeons
  - Fire resistance gear for Onyxia
  - Join a raiding guild (ticks itself once you're in a guild)
  - Legacy: clear every level 46-60 dungeon, explore the whole world map, Legacy talents
  - Weekly Field of Honor
  - Darkspear Islands reputation to Honored
  - Merchant's Favor crates
  - Cooking, First Aid and Fishing
- Some Hyjal quests have no published quest ID yet, so those steps need a manual tick.

## v0.1.1 (2026-11-30)
- Fixed: the Checklist window could draw underneath other UI elements. It now stays on top.

## v0.1.0 (2026-11-30)
- First release: Next 3 plan, progress lanes, automatic ticks, gear lane with pre-raid best-in-slot, guild sync, and the suggestion inbox.

# ⚽ Ryzen Hub

A clean, modular Roblox script hub hosted on GitHub.

## 🚀 Official Loadstring
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ryzenloader/Ryzen-Hub/main/loader.lua"))()
```

## 🎮 Supported Games
- **Ragdoll Soccer**
- **Voxel Wars**
- **The Strongest Battlegrounds**
- **Universal Emotes & Animations** (Just a Baseplate only)

## ➕ Adding a game

Add an entry to `SupportedGames` in `loader.lua`:

```lua
[123456789] = { Name = "Game Name", File = "game_name.lua" },
```

Then upload the script to `games/game_name.lua`.

The loader checks `game.PlaceId` and `game.GameId` against the table. If the game
isn't listed, it falls back to `games/universal.lua` on **Just a Baseplate** only —
all other unsupported games show a "not supported" notification.

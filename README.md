# ⚽ Ryzen Hub

A clean, modular Roblox script hub hosted on GitHub.

## 🚀 Official Loadstring
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ryzenloader/Ryzen-Hub/main/loader.lua"))()
```

## 🎮 Supported Games
- **Ragdoll Soccer**
- **Voxel Wars**
- **Universal Emotes & Animations** (All Games)

## ➕ Adding a game

1. Upload the game script to `games/<file>.lua` (e.g. `games/grow_a_garden.lua`).
2. Add one entry to `Games` in `loader.lua`:

```lua
{
    Name = "Grow a Garden",
    File = "grow_a_garden.lua",
    Places = {
        126884695634066, -- PlaceId
        9876543210,      -- more PlaceIds / GameIds for the same script
    },
},
```

The loader checks `game.PlaceId` and `game.GameId` against every `Places` list, so
one entry can cover a game with several places (like Ragdoll Soccer). Anything
not listed falls back to `games/universal.lua`.

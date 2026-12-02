# King Queen Game

A multiplayer hidden-role party game for **4–6 players** with **one thief**, built with **Godot 4.7**.

![King Queen Game screenshot](screenshot.png)

## Play

- **Android:** install `build/king-queen.apk`.
- **From source:** open the project with Godot 4.7 and run `lobby.tscn`.

## Features

- Online multiplayer over ENet (create room, join by address, find nearby rooms)
- Offline table vs bots
- Hidden roles with role reveal
- Touch and mouse support

## Project layout

| Path | Purpose |
|------|---------|
| `lobby.tscn` / `lobby.gd` | Main menu and multiplayer lobby |
| `game.tscn` / `game.gd` | Gameplay |
| `role_reveal.tscn` | Hidden role reveal |
| `net/` | Networking services |
| `audio/`, `ui/`, `icon/` | Assets |
| `build/` | Exported Android APK |

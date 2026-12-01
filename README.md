# ♔ CHESSLATRO

**Chesslatro** is a 64-square chess deckbuilder roguelike built in **Godot 4** with **Blender**-rendered 3D chess piece & trophy art. Draft enchanted pieces, stack economy and recovery relics, manage high-stakes permadeath & 75% post-battle buybacks, and climb the ELO ladder across 12 Mode × Speed combinations.

### 🔗 Play & Download
- **▶ Play Live in Browser (GitHub Pages):** https://strangis23.github.io/chesslatro/
  - Direct game launch: https://strangis23.github.io/chesslatro/play/index.html
- **⬇ Download Android APK:** [Latest Release (`chesslatro.apk`)](https://github.com/Strangis23/chesslatro/releases/latest/download/chesslatro.apk)

---

## ✨ Features

- **64-Square Grandmaster Campaign**: Progress square-by-square across an 8×8 campaign map. Face Minor Bosses every 4th match and Major Bosses every 8th match with escalating AI search depth, promoted enemy armies, and boss modifiers.
- **Live ELO Rating Progression**: Tracks both Enemy ELO (combining AI search skill + board army power) and your live Player Run ELO across the campaign.
- **High-Stakes Piece Loss & 75% Buyback**: Advanced pieces lost in battle revert to standard pieces and enter the Armory's **✚ Buyback** tab at 75% of their original cost—buy them back immediately after the match or lose them permanently.
- **Mid-Campaign Prestige Reset**: Beating Row 4 (Square 32) resets your drafted board pieces while awarding a boss stipend, testing your economy and interest management.
- **8 Enchanted Piece Abilities**: *Explosive, Double Move (Legendary), Shielded, Phoenix, Frost, Sniper, Spectral,* and *Midas*.
- **20 Economy, Combat & Recovery Relics**: Including *Field Medic*, *Salvage Corps*, *War Insurance*, and *Soul Anchor*.
- **3 Army Modes × 4 Speeds (12 Trophy Combinations)**:
  - **Modes**: *Normal* (pawns replace pawns, back row unrestricted), *Unrestricted* (any non-King slot holds any non-King piece), *Restricted* (strict piece-type matching).
  - **Speeds**: *Normal (Untimed)*, *Rapid (10m)*, *Blitz (3m)*, *Bullet (1m)*.
- **Mobile-First & Desktop Responsive UI**: Tabbed Armory, Campaign Map, and Trophy Cabinet with smooth touch-scroll support.

---

## 🛠️ Development & Building

### Requirements
- **Godot Engine 4.x** (tested with Godot 4.7)
- **Blender 5.x** (optional, for regenerating 3D piece/trophy renders via `tools/`)

### Running Tests
```bash
# Core FIDE chess engine & special ability rules
flatpak run org.godotengine.Godot --headless --path . -s tests/test_chess_rules.gd

# Full roguelike campaign, economy, buyback, ELO & mobile layout suite
flatpak run org.godotengine.Godot --headless --path . -s tests/test_chesslatro.gd
```

### Exporting
- **Web (GitHub Pages)**: Exports to `docs/play/index.html` using the `Web` preset in `export_presets.cfg`.
- **Android**: Exports a signed APK to `build/chesslatro.apk` using the `Android` preset in `export_presets.cfg`.

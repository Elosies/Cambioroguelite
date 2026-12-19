# Beta – Schritt 1: Bestandsaufnahme

Quelle: `scripts/run/run_data.gd`, `scripts/cosmetics/cosmetic_data.gd`, Anleitungen 05/09/10.
Alle unten gelisteten IDs haben eine Effekt-Implementierung im Code (per grep geprüft).

## Ist-Stand

| Bereich | Anzahl | Inhalt |
|---|---|---|
| Bosse | 9 (8 + Endboss) | The Dealer, Madame Vex, The Rat King, Old Grin, The Accountant, Hollow Jack, The Widow, The House, **Heartbound Heiress** (Signatur-Cheats, eigene 3D-Szene) |
| Boss-Cheats | 10 allgemein + 2 Signatur | marked_deck, xray, short_hand, slippery, overtime, crooked, blindfold, pickpocket, heavy_crown, quick_hands; heart_seal, heartbreak |
| Charms (passiv) | 15 | common: hourglass, third_eye, iron_gut, sticky_fingers, piggy_bank, coupon · rare: cold_hands, lead_weight, second_wind, golden_touch, spyglass, phoenix · legendary: midas, oracle, double_agent |
| Items (Einmalgebrauch) | 3 | peek_potion, opera_glass, sand_timer |
| Instant | 1 | heart (+1 Leben) |
| **Items gesamt (Shop)** | **19** | |
| Karteneffekte (Spells) | 6 | anchor, bounty, hollow, golden, echo, thorn |
| KI-Persönlichkeiten | 4 | cautious, reckless, slammer, shark |
| Charaktere | 1 Platzhalter + 1 Boss-Modell | robot (Platzhalter), Heiress (nur Boss; nicht spielbar, `CHARACTER_SLOTS` = 4) |
| Hüte | 2 Platzhalter | top_hat, party_hat |
| Stages | 8 + Endlos | Schwierigkeitskurve via `skill`, `turn_cap`, `qualifier_threshold`, `boss_cheat_count`, `rarity_roll` |
| Shops | Shop + Markt | Charms/Items/Spells, Reroll, Karte entfernen, Verkaufen |

## Lücken laut Anleitungen

- **05 Content as Data**: Die Anleitung zeigt nur Beispiel-Einträge (hourglass, peek_potion, anchor, bounty, marked_deck, cautious, reckless). Neue Inhalte = Zeile in `SHOP_ITEMS` / `SPELLS` / `CHEATS` / `BOSSES` + Effekt in `run.gd` / `cambio_game.gd` / `cambio_ai.gd`. Boss-Liste und Signatur-Cheats (`signature`, `cheats`, `scene`) sind in der Anleitung nicht dokumentiert.
- **09 Results/Progression**: Keine Inhaltslücken, aber Endlos-Modus (`choose_endless`), Profil/Statistik (`_record_profile`) und Boss-Titel mit römischen Zahlen sind nicht beschrieben.
- **10 Shops/Market**: Kein Angebot für Hüte/Cosmetics, keine Boss-Belohnungen (Charm-Wahl), nur 1 Instant-Item; neue Instants brauchen einen `if o.id == …`-Zweig in `buy`.
- Cosmetics: keine echten Charaktere/Hüte, kein Freischalt-System (alles sofort wählbar).
- Nur 3 Rarity-Stufen; Spells nur 6, keine Legendary-Spells.

## Beta-Ziel (Vorschlag – bitte anpassen)

| Bereich | Ist | Beta-Ziel | Fehlt |
|---|---|---|---|
| Bosse | 9 | 8 + Endboss (erreicht) | Cheats bei Bossen 4–8 ggf. variieren |
| Items (Shop) | 19 | 20–25 | 1–6 |
| Karteneffekte | 6 | 8–10 | 2–4 (inkl. 1–2 legendary) |
| Charaktere (spielbar) | 0 echte | 3 | 3 (Robot ersetzen) |
| Hüte | 2 Platzhalter | 5 | 3–5 echte |
| Instants | 1 | 2–3 | 1–2 (z. B. Gold, Slot) |
| Doku | 05/09/10 | Lücken oben schließen | – |

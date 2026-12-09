---
name: user-nahrani
description: Nahrání velkého množství záběrů z externího SSD do knihovny. Před přidáním zkontroluje složky (vynechá skryté soubory macOS, proxy a náhledy z kamery), najde stejná jména klipů ze dvou kamer, nečitelné a nepodporované soubory a klipy bez zvuku, a odhadne čas zpracování. Pak klipy přidá a pustí analýzu. Použij, když uživatel chce „nahrát záběry“, „přidat záběry z SSD / z P7 / z karty“ nebo „založit projekt ze složky se záběry“.
---

# Skill: Nahrání záběrů z SSD

Záběry zůstávají na SSD. Nic nekopíruj ani nepřekódovávej (Mac má málo místa). Knihovna si jen pamatuje cesty k souborům.

## 1. Najdi záběry

- Výchozí disk je SSD ze sekce „Tento počítač“ v `CLAUDE.local.md` (u Tomáše `/Volumes/P7`). Když není v `/Volumes`, řekni uživateli, ať ho připojí, a počkej.
- Složku se záběry ber od uživatele. Když ji neřekl, nabídni „Složku se záběry“ z „Tento počítač“, nebo ho nech vybrat v okně: `osascript -e 'POSIX path of (choose folder with prompt "Vyber složku se záběry")'`. Doporučená struktura je složka na každý den a kameru, a v ní celá kopie karty: `/Volumes/<SSD>/<projekt>/<den>_<kamera>/PRIVATE/M4ROOT/CLIP/C####.MP4`.

## 2. Knihovna musí existovat dřív než kontrola

Kontrola díky tomu přeskočí klipy, které už v knihovně jsou, a může klipy přejmenovat odkazem.

- **Existující knihovna:** spusť migraci podle AGENTS.md, pokud je potřeba, a pokračuj.
- **Nová knihovna:** projdi otázky ze skillu `create-library`. Jazyk je `sk` nebo `cs`, kamera točí často slovensky. Editor je `premiere`. Knihovnu ale založ **bez záběrů**:
  ```bash
  zsh -c "ruby -e \"require_relative 'lib/buttercut/library'; Library.create('<lib>', language: 'sk', editor: 'premiere', transcript_refinement: true, media_paths: [])\""
  ```

## 3. Kontrola

```bash
zsh -c 'ruby skills/user-nahrani/scan_footage.rb "/Volumes/<SSD>/<složka>" --library <lib> --list libraries/<lib>/misc/nahrani_$(date +%Y%m%d_%H%M).txt'
```

Výsledek přepiš uživateli stručně a česky: kolik klipů, kolik GB a hodin, formáty, odhad času, volné místo. Pak podle stavu:

| Výsledek | Co udělat |
|---|---|
| exit 0 | Pokračuj krokem 4. |
| exit 2, **STEJNÁ JMÉNA** | Dvě kamery (nebo vynulované číslování) mají stejné jméno klipu. V knihovně by si přepsaly přepisy. Vysvětli to a zeptej se, jestli klipy přejmenovat podle karty. Při ano spusť znovu s `--odkazy`. Vzniknou odkazy `libraries/<lib>/odkazy/<karta>_<klip>.MP4`, originály na SSD zůstanou beze změny. |
| Bez zvuku | Ty klipy nebudou mít přepis (záběry na střih, B-roll). Jen to oznam. |
| Nečitelné / nepodporované | Vyjmenuj je. Nepodporované nabídni převést přes `misc-task` až po souhlasu, protože převod zabere místo. |
| Více formátů | Upozorni třeba na 25p mezi 50p klipy nebo na HD mezi 4K. Sekvence v Premiere se řídí prvním klipem. |
| Volno na Macu pod 5 GB | Upozorni před zpracováním. |

## 4. Přidej a zpracuj

1. **Víc než 30 klipů a nová knihovna:** nejdřív přidej jen vzorek, prvních 10 řádků seznamu (`head -10`), a zpracuj ho (bod 3). Ukaž uživateli kousek přepisu (`misc/segmenty/`), ať potvrdí jazyk a kvalitu. Pak přidej zbytek.
2. Přidání po dávkách 100 (cesty mohou obsahovat mezery):
   ```bash
   tr '\n' '\0' < <seznam.txt> | xargs -0 -n 100 zsh -c 'ruby lib/buttercut/library.rb <lib> add_media "$@"' _
   ```
3. Zpracování pusť **na pozadí** (Bash `run_in_background`) a průběh nesleduj, šetří to tokeny:
   ```bash
   zsh -c 'ruby skills/user-nahrani/nocni.rb <lib>'
   ```
   Skript udělá přepisy (jeden neúspěšný pokus zopakuje), kontaktní archy, krátké segmenty pro Třídiče, rychlé popisy z přepisu (bez AI) a zálohu. Spánek Macu hlídá sám. Na konci pošle notifikaci a vypíše jeden řádek stavu. Exit 0 = knihovna připravená ke střihu. Při exit 1 spusť `ruby lib/buttercut/library.rb <lib> incomplete_media` a chybějící klipy dořeš přes `process-library`.
   - Rozhovory: stačí rychlé popisy. Třídič pracuje se segmenty.
   - Hodně B-rollu, nebo uživatel chce popisy obrazu: přidej `--bez-popisu` a popisy pak udělej přes `process-library` (AI popisy stojí tokeny).
   - Stav kdykoli: `ruby skills/user-nahrani/nocni.rb <lib> --stav`.

   Před dlouhým zpracováním řekni uživateli: ať nechá Mac na nabíječce a SSD připojený a ať zavře střižnu (přepis potřebuje skoro všechnu paměť). Po přerušení stačí spustit znovu, pokračuje se tam, kde se skončilo. Nech `parallel_jobs: 2`, víc procesů Mac s 16 GB nezvládne.
4. Další karty později: stejný postup se stejnou složkou nebo s novou. Kontrola přeskočí to, co už v knihovně je.

## Poznámky

- **Disk nepřejmenovávej.** Cesty i odkazy obsahují `/Volumes/<SSD>`. Když se název změní, `verify_media` navrhne `relink` pro přímé cesty. Odkazy v `odkazy/` je pak nutné vytvořit znovu (`--odkazy`).
- **Premiere:** doporuč Media Cache na SSD (Settings → Media Cache), jinak zaplňuje Mac.
- **Odhad času** vychází z měření na M2 s 16 GB RAM. Silnější Mac je rychlejší. Přepis trvá asi 24 s na klip plus čtvrtinu délky klipu, kontaktní arch asi 15 s na klip, 2 klipy běží najednou.
- Testy: `bundle exec rspec skills/user-nahrani/`.

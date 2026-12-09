---
name: user-otazky
description: Protřídí rozhovorové klipy do struktury Intro → Otázky (v každé jen její odpovědi) → Outro („have AI nice day“) a pošle je do Premiere jako biny se sekvencemi. Použij, když uživatel chce „protřídit klipy“, „cullit“, „roztřídit podle otázek“, „připravit do Premiere“, „udělat hrubý střih rozhovoru“ nebo zmíní intro/otázky/outro.
---

# Skill: Otázky — culling rozhovoru do Premiere

Výsledek: jeden XML soubor. Po importu do Premiere obsahuje:

```
00 Hrubý střih          ← sekvence: intro + všechny „keep“ odpovědi + outro
01 Intro/Intro          (+ Intro – možná)
02 Otázky/Q01 – <téma>/Q01 Odpovědi   (+ Q01 Možná)
02 Otázky/Q02 – <téma>/…
03 Outro/Outro          (+ Outro – možná)
```

Mluv česky a jako střihač. Knihovnu jmenuj bez pomlček („Test Rozhovor“).

## 1. Knihovna a připravenost

1. Vyber knihovnu (`ruby lib/buttercut/library.rb recent 5`, když není jasné jakou).
2. `ruby lib/buttercut/library.rb <lib> ready`. Pokud vrátí nenulu, nejdřív spusť skill `process-library`.
   - Jazyk: záběry jsou často **slovensky**. Před přepisem ověř jazyk z prvního klipu a nastav `language` (`sk` / `cs`). Pro sk i cs používej model `turbo`.

## 2. Seznam otázek

**Projekt ve více dnech (`user-koordinace`):** otázky ber jen z `rozhovory/projekty/<projekt>/otazky.yaml`. Čísla a témata neměň, podle nich se dny spojují do jednoho binu. Zbytek tohoto kroku přeskoč.

Zeptej se uživatele (AskUserQuestion nebo volný text), jestli má seznam otázek.
- **Má ho:** použij jeho znění a pořadí.
- **Nemá ho:** odvoď otázky ze shrnutí a přepisů (`rg` do `libraries/<lib>/transcripts/`, otázky tazatele bývají slyšet na začátku klipů). Návrh mu ukaž ke schválení. Otázky si nikdy nevymýšlej. Když otázka v záběru není, pojmenuj téma podle odpovědi a napiš to.

## 3. Třídění (agenti Třídič)

Nejdřív připrav krátké segmenty (věty s časy, ~10× menší než přepis). Je to rychlé a opakovatelné:

```bash
ruby -r ./skills/user-nahrani/nocni -e 'Nocni.write_segments(Library.find(ARGV[0]))' <lib>
```

Klipy rozděl do dávek po 15–20 a pošli je agentům `user-tridic`, nejvýš 4 najednou. Každému předej:
- název knihovny, seznam otázek (číslo, téma, znění),
- pro každý klip: soubor, cestu k segmentům `libraries/<lib>/misc/segmenty/<klip>.txt` a ke kontaktnímu archu.

Sám přepisy ani archy nečti. Stačí ti JSON od Třídičů.

Třídič vrátí JSON segmentů (`role: intro|otazka|outro|drop`, `cislo`, `in`, `out`, `hodnoceni`, `duvod`, `jistota`). Do knihovny nezapisuje.

Výsledky slož v hlavním vlákně do `libraries/<lib>/otazky.yaml` (formát: `skills/user-otazky/otazky_template.yaml`). U každé otázky seřaď keep odpovědi od nejlepší. Pravidla, podle kterých Třídič hodnotí:
- **keep:** celá, plynulá odpověď. Z opakovaných pokusů většinou poslední čistý.
- **maybe:** použitelné, ale slabší (zakoktání, horší pokus, nejisté přiřazení `jistota < 0,6`).
- **drop:** přípravy, klapka, přeřeknutí, hledání slov, mimo téma, technická chyba (rozostření, šum).
- **Outro „have AI nice day“:** hledej varianty přepisu (`rg -i "nice day|najs|nais|have a"`). Když ho nikdo neřekl, nech `outro: []` a řekni uživateli, že se outro dodělá jako grafika.

## 4. Storyboard ke schválení

Před exportem ukaž uživateli krátký přehled: na každou otázku počet keep/maybe/drop, celkovou délku a sporná místa (nízká jistota). Zeptej se, jestli něco přesunout. Změny zapiš do `otazky.yaml`.

## 5. Stavba sekvencí a XML

```bash
ruby lib/buttercut/library.rb <lib> verify_media     # všechny záběry musí být „ok“
ruby skills/user-otazky/build_cuts.rb <lib>
```

`build_cuts.rb` přichytí střihy k celým slovům a celým větám (0,2 s před, 0,3 s za; nikdy nezasáhne do sousedního slova). Pak vyrobí YAML a XML pro každou sekvenci, sloučí je do `<lib>_otazky.xml` s biny a napíše `report.md`. Vypíše JSON s cestami.

Když `verify_media` hlásí chybějící záběry, postupuj podle `skills/cut/missing_footage.md`.

## 6. Kontrola

```bash
ruby skills/user-otazky/check_cut.rb <dir>
```

Skript projde všechno strojově: useknutá slova, krátké a dlouhé úseky, useknuté věty, stejný záběr ve dvou otázkách, otázky bez odpovědi, outro, XML a dostupnost záběrů. Vypíše `STAV` a seznam. Agenta `user-kontrolor` pouštěj jen tehdy, když uživatel chce hlubší kontrolu obsahu. Opravy dělej v `otazky.yaml` a znovu spusť `build_cuts.rb`. Nikdy neupravuj XML ručně.

## 7. Předání do Premiere

1. `ruby lib/buttercut/library.rb <lib> export_copy`. Při `status: copy` zkopíruj `<lib>_otazky.xml` do `folder`.
2. Pokud je v `libraries/settings.yaml` `open_in_editor_after_export: true`, otevři XML v editoru ze sekce „Tento počítač“ v `CLAUDE.local.md` (`open -a "<název aplikace>" "<xml>"`).
3. Uživateli řekni: soubor, počet otázek a sekvencí, celkovou délku hrubého střihu a co zůstalo jako „možná“. Cestu k YAML neuváděj.

Postup importu v Premiere: **File → Import** → vyber XML. Vznikne bin se jménem souboru a uvnitř složky 00–03.

## Barvy

Pro color grading použij skill `user-color` (LUT S-Log3 → Rec.709 + look, analýza expozice a WB, náhledy).

## Pravidla

- Single-track: každý střih je tvrdý i ve zvuku. Žádné B-roll přes hlas.
- Zdrojová videa nikdy neměň ani nekopíruj.
- Do `library.yaml` zapisuje jen hlavní vlákno přes `library.rb`. Agenti nikdy.
- Testy nástrojů: `bundle exec rspec skills/user-otazky/`

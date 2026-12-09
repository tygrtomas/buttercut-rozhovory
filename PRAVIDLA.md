# Claude Video Editor — společná pravidla (nad ButterCutem)

Sdílí je všichni, kdo mají repo `rozhovory/`. Načítají se z `CLAUDE.local.md` (`@rozhovory/PRAVIDLA.md`). Věci jen pro jeden počítač (disk, Mac, střižna) jsou v `CLAUDE.local.md` v sekci „Tento počítač“. Při rozporu s AGENTS.md platí tento soubor.

## Kdo a co

- Uživatel je střihač. Mluv s ním **česky** a slovníkem střihu (klip, záběr, sekvence, bin, hrubý střih, odpověď, look). Žádný programátorský žargon.
- Hlavní účel je **culling** spousty rozhovorových klipů ve struktuře:
  **Intro → Otázky (v každé jen její odpovědi) → Outro „have AI nice day“.**
- Střižna je volitelná. Jestli nějaká je a jak přesně se jmenuje, najdeš v `CLAUDE.local.md` (Tento počítač).

## Který skill kdy

| Uživatel chce… | Skill |
|---|---|
| nahrát / přidat záběry z SSD, založit projekt ze složky | **`user-nahrani`** (kontrola → `add_media` → `nocni.rb`) |
| založit prázdný projekt, zpracovat přidané záběry | `create-library`, `process-library` (ButterCut) |
| protřídit klipy podle otázek, culling, hrubý střih rozhovoru | **`user-otazky`** |
| práce ve dvou (den 1 / den 2), koordinátor, zprávy, předání, spojení dnů | **`user-koordinace`** |
| barvy, LUT, převod logu, color grading | **`user-color`** |
| jiný střih (selects, scéna) | `cut` (ButterCut) |

## Agenti (`.claude/agents/`)

- `user-tridic` (Sonnet): třídí dávku klipů k otázkám. Pouští se paralelně, max. 4 najednou, po 15–20 klipech.
- `user-kontrolor` (Sonnet): hlubší QA obsahu, jen na přání. Běžnou kontrolu dělá `check_cut.rb`.
- `user-kolorista` (Sonnet): LUTy, měření, náhledy, doporučení pro Lumetri.
- Agenti nikdy nezapisují do `library.yaml`. To dělá jen hlavní vlákno přes `ruby lib/buttercut/library.rb`.

## Kamera a záběry

- Sony A7 IV (ILCE-7M4), **S-Log3 / S-Gamut3.Cine**, XAVC S 3840×2160 **50p**, 10bit 4:2:2, ~200 Mb/s (≈ 470 MB na 17 s), long GOP (klíčový snímek zhruba každých 20 snímků, proto `rozdel.rb` řeže po celých GOP), timecode 25 fps.
- Jazyk záběrů je často **slovenština**. Před přepisem ověř jazyk z prvního klipu a nastav `language` knihovny (`sk` nebo `cs`). Model WhisperX: `turbo`.
- Záběry leží na externím SSD (název v Tento počítač). Disk nepřejmenovávat: cesty v knihovnách na něj odkazují.
- Záběry **nikdy nekopíruj ani nepřekódovávej**, jen se na ně odkazuj. Kontaktní archy a náhledy jsou malé JPG.
- Před každým přidáním záběrů spusť kontrolu `skills/user-nahrani/scan_footage.rb`. Hlídá skryté `._` soubory z exFAT, proxy `SUB/`, stejná jména klipů ze dvou kamer a odhadne čas.

## Úspora tokenů (platí vždy)

- Odpovědi uživateli piš ve stylu skillu `caveman` (úroveň full): výsledek první, žádná vata. Normálně jen u varování, nevratných kroků a když se uživatel ptá „proč/jak“.
- Při psaní a úpravě skriptů a skillů se řiď skillem `ponytail`: nejdřív hledej hotové, pak nejmenší změna.
- Dlouhé zpracování (`skills/user-nahrani/nocni.rb`) a čekání na zprávy (`koordinace.rb cekej`) pouštěj na pozadí a log nečti. Stačí poslední řádek.
- Nečti, co přečte skript: kontrolu střihu dělá `skills/user-otazky/check_cut.rb`, Třídič čte `misc/segmenty/*.txt`. Přepisy JSON a kontaktní archy čti jen cíleně (`rg`, jeden klip).
- Agenti: Třídič a Kolorista na Sonnetu. Kontrolora pouštěj jen na výslovné přání.

## Repo `rozhovory/`

- Skilly `skills/user-*`, agenti `.claude/agents/user-*.md` a `NAVOD.md` jsou odkazy do `rozhovory/`. Úpravy se dělají tam a sdílí se přes git (`git -C rozhovory pull` / `push`).
- Do repa nikdy nepatří `libraries/` (přepisy, archy), záběry ani `CLAUDE.local.md`. Výjimka: předávka hotového střihu přes `koordinace.rb predej` (jen YAML, XML a report).
- Testy: `bundle exec rspec skills/user-otazky/ skills/user-nahrani/ skills/user-koordinace/`, `python3 -m unittest discover -s skills/user-color -p 'test_*.py'`.

## Výstupy

- Hlavní výstup jsou **roztříděné klipy** z `skills/user-otazky/rozdel.rb`: MOV v originální kvalitě (S-Log3, bez LUTu), ve složkách podle otázek, na SSD se záběry. Postup je: vyčistit a roztřídit → lidé vyberou použitelné klipy → teprve pak barvy a střih.
- XML pro střižnu vzniká vždy taky. Kopíruje se do `export_location` z `libraries/settings.yaml`. Ve střižně se otevře jen tehdy, když je v „Tento počítač“ uvedená.

## Později (zatím nedělat bez pokynu)

- Premiere MCP (hetpatel-11/Adobe_Premiere_Pro_MCP), aby Claude ovládal Premiere přímo.
- Animované outro „have AI nice day“ (HyperFrames / After Effects).
- Style sheet z referenčních reelů (yt-dlp).

# Claude Video Editor: návod

Claude tu za vás vyčistí a protřídí rozhovorové klipy. Výsledek jsou **klipy ve složkách podle otázek** na SSD, v původní kvalitě a bez barev (S-Log3). Střižna k tomu není potřeba. Z nich pak vyberete použitelné a teprve ty upravujete:

```
01 Intro/       Intro – 01 C4801 od 0m03s.mov …
02 Otázky/Q01 – <téma>/   Q01 Odpovědi – 01 C4805 od 0m09s.mov …   (+ Q01 Možná – …)
03 Outro/       Outro – 01 C4890 od 2m10s.mov
```

Klip začíná a končí o pár desetin sekundy dřív a později než odpověď (kamera ukládá snímky po skupinách). Klipy se nepřekódovávají, takže jsou hotové za pár minut.

Kdo má Premiere Pro nebo DaVinci Resolve, dostane navíc XML s biny a sekvencemi:

```
00 Hrubý střih        ← intro + všechny dobré odpovědi + outro, za sebou
01 Intro / Intro
02 Otázky / Q01 – <téma> / Q01 Odpovědi   (+ Q01 Možná)
           / Q02 – <téma> / Q02 Odpovědi   …
03 Outro / Outro      („have AI nice day“)
```

Umí taky barvy: převede S-Log3 z Sony A7 IV do normálního obrazu, změří expozici a vyvážení bílé a připraví LUTy pro Lumetri.

---

## 1. Jak začít

1. Otevřete aplikaci Claude, záložku **Code**.
2. Jako složku zvolte `~/Desktop/prace/Claude_VideoEditor`.
3. Začněte **novou konverzaci**. Jen v nové konverzaci se načtou agenti Třídič, Kontrolor a Kolorista.
4. Pište česky, normálně jako kolegovi ve střižně.

## 2. Věty, kterými začít

**Nový projekt (záběry z jednoho natáčení):**
> Nahraj záběry z P7, složka Rozhovory. Založ pro ně knihovnu Rozhovory Prosinec, mluví se slovensky.

Claude záběry nekopíruje, jen si je zaeviduje. Nejdřív je zkontroluje (viz kapitola 3), pak udělá přepis řeči, kontaktní archy (mřížku snímků) a krátký popis každého klipu. Velké natáčení je práce na noc.

**Záběry z P7 do existující knihovny:**
> Přidej do knihovny Rozhovory Prosinec záběry z /Volumes/P7/Rozhovory/Den2_A.

**Protřídění podle otázek (culling):**
> Protřiď klipy z knihovny Rozhovory Prosinec podle otázek. Otázky jsou:
> 1. Jak používáte AI v práci?
> 2. Co vás na Copilotu překvapilo?
> 3. Co byste doporučili kolegům?

Claude ukáže přehled: co jde do intra, které odpovědi patří ke které otázce (dobrá / možná / vyhodit) a proč. Teprve po vašem „ok“ vyřízne klipy do složek na SSD (a vyrobí XML pro střižnu, když ji máte).

**Barvy:**
> Udělej color grading pro knihovnu Rozhovory Prosinec.

Claude vyrobí LUTy v několika lookách, ukáže náhledy před/po a doporučí hodnoty do Lumetri pro klipy, které se od ostatních liší (tmavší, teplejší…).

**Úpravy po kontrole:**
> V otázce 2 posuň konec odpovědi z C4810 o půl sekundy dál.
> Odpověď z C4815 patří k otázce 3, ne ke 2.
> Vyhoď z intra ten záběr, kde se směje.

Claude upraví mapu otázek a XML vyrobí znovu.

## 3. Nahrání velkého množství záběrů z P7

_P7 je název Tomášova SSD. Na jiném počítači si všude dosaďte název svého disku (je v `CLAUDE.local.md`, sekce „Tento počítač“)._

**Kopírování z karet na P7**
- Kopírujte vždy celou kartu do vlastní složky podle dne a kamery, např. `P7/Rozhovory/Den1_A/`, `P7/Rozhovory/Den1_B/`.
- P7 **nepřejmenovávejte**. Knihovna si pamatuje cesty `/Volumes/P7/…`.
- Do 1 TB se vejde zhruba 10 hodin záběrů z A7 IV (XAVC S-I 4K 50p).
- Před odpojením P7 vždy vysuňte (Eject).

**Kontrola před nahráním (dělá Claude sám)**
- Najde jen skutečné klipy. Vynechá skryté soubory `._`, které macOS vytváří na exFAT discích, proxy ze složky `SUB`, náhledy a XML.
- Ohlásí klipy bez zvuku, poškozené soubory a nepodporované formáty.
- Najde **stejná jména klipů** ze dvou kamer (obě mají třeba `C0001.MP4`). Navrhne pak přejmenování podle karty (`Den1_B_C0001.MP4`). Udělá to jen odkazem, originály na P7 zůstanou beze změny.
- Spočítá hodiny záběrů a odhadne, jak dlouho poběží zpracování.

**Postup**
1. Nové natáčení: Claude nejdřív zpracuje vzorek 10 klipů a ukáže vám kousek přepisu. Potvrdíte jazyk a kvalitu.
2. Pak pustí zbytek na pozadí. Mac nechte na nabíječce a P7 připojený. Premiere mějte zavřené, přepis potřebuje skoro všechnu paměť. Uspání hlídá skript sám. Až bude hotovo, ozve se notifikace „ButterCut – noční zpracování“.
3. Další karty přidáte kdykoli stejnou větou. Co už v knihovně je, se přeskočí.

**Zpracování přes noc bez Clauda.** Když už jsou klipy v knihovně, můžete zpracování pustit sami v Terminálu (ve složce projektu) a jít spát:

```bash
zsh -c 'ruby skills/user-nahrani/nocni.rb rozhovory-prosinec'
```

Místo `rozhovory-prosinec` napište název vaší knihovny (s pomlčkami). Stav kdykoli zjistíte, když na konec přidáte `--stav`. Po přerušení stačí příkaz spustit znovu.

**Kolik to trvá (měřeno na tomto Macu):** přepis asi 25 s na klip plus čtvrtina jeho délky, kontaktní arch asi 15 s na klip, 2 klipy najednou. 300 klipů po 2 minutách (10 h záběrů) je zhruba 4 hodiny, tedy jedna noc.

**Premiere:** v Settings → Media Cache nastavte složku na P7, jinak cache zaplní Mac. Přehrávejte v rozlišení 1/2.

## 4. Agenti (pomocníci, které Claude pouští sám)

| Agent | Co dělá |
|---|---|
| **Třídič** | Projde dávku 15–20 klipů a ke každé odpovědi napíše, ke které otázce patří, kde začíná a končí, jestli je dobrá a proč. Čte jen věty s časy, ne celé přepisy, takže je rychlý a levný. Běží až 4 najednou. |
| **Kontrolor** | Hlubší kontrola obsahu, jen když o ni řeknete. Běžnou kontrolu před Premiere (useknutá slova, chybějící záběry, délky, duplicity, XML) dělá skript za pár sekund. |
| **Kolorista** | Vyrobí LUTy, změří expozici a teplotu každého klipu, udělá náhledy a navrhne korekce. |

Nic z toho nemění vaše originální záběry.

## 5. Import do Premiere

Claude po exportu XML sám otevře v Premiere Pro 2027. Když se to nepovede:

1. V Premiere otevřete nebo vytvořte projekt.
2. **File → Import…** a vyberte soubor ze složky `exporty/` (např. `exporty/test-rozhovor_otazky.xml`).
3. V Project panelu se objeví biny 00 Hrubý střih, 01 Intro, 02 Otázky a 03 Outro.
4. Pokud jsou klipy červené (offline), nejspíš není připojený disk se záběry. Připojte ho a dejte **File → Link Media…**.

Sekvence jsou 3840×2160, 50 snímků/s, stejně jako záběry.

## 6. LUT a barvy v Premiere

Máte dvě cesty. Vyberte **jen jednu**, jinak se log převede dvakrát a obraz bude přepálený.

**A) LUT od Clauda (doporučeno):**
1. Nad celou sekvenci dejte **Adjustment Layer** (File → New → Adjustment Layer).
2. Lumetri Color → **Basic Correction → Input LUT → Browse…** → `exporty/slog3_clean.cube` (nebo jiný look z `libraries/<knihovna>/color/`).
3. Jednotlivé klipy dolaďte v Lumetri podle doporučení Koloristy (expozice, teplota). Pleť by na Waveformu měla být kolem 60–70 IRE.

**B) Barevná správa Premiere:**
1. Na klipech nechte **Auto Detect Log** (převod do Rec.709 udělá Premiere).
2. Jako look použijte LUT „jen look“, který Claude vyrobí bez převodu (řekněte mu „chci LUT jen jako look, převod dělá Premiere“). Dejte ho do **Creative → Look**.

Looky: `neutral` (čistý převod), `clean` (lehce vyčištěný kontrast), `warm` (teplejší), `teal-orange` (filmový), `contrast` (výraznější).

## 7. Když něco nejde

| Problém | Řešení |
|---|---|
| Přepis komolí slova | Nejspíš je nastavený špatný jazyk. Řekněte „záběry jsou slovensky“ (nebo česky). Claude přepis udělá znovu. |
| Odpověď je useknutá uprostřed slova | Řekněte, u které otázky a klipu. Kontrola před exportem to většinou chytí předem. |
| Zpracování se přerušilo (uspání, odpojený P7) | Spusťte ho znovu. Pokračuje tam, kde skončilo. |
| V Premiere jsou klipy offline | Připojte disk se záběry a použijte File → Link Media… |
| Claude nezná agenty Třídič/Kontrolor/Kolorista | Začněte novou konverzaci ve složce projektu. |
| Málo místa na disku | Claude záběry nekopíruje. Místo zabírají jen přepisy a malé náhledy. Staré knihovny můžete zálohovat a smazat („zálohuj knihovnu …“). |
| Claude hlásí „stejná jména“ | Točili jste na dvě kamery. Odsouhlaste přejmenování podle karty. |
| Klipy jsou „missing“ / offline | P7 není připojený nebo se přejmenoval. Připojte ho pod jménem P7. |
| Chci novější verzi ButterCutu | Řekněte „aktualizuj ButterCut“. |

## 8. Co je nainstalované

Vše je v uživatelské složce, bez hesla správce:

- **ButterCut**: jádro (knihovny, přepisy, export pro Premiere) přímo v této složce.
- **Ruby 3.3.6 a Python 3.12.8** přes mise (`~/.local/bin/mise`).
- **FFmpeg 8.1.1** ve složce `dependencies/`.
- **WhisperX 3.8.6** (přepis řeči, model `turbo`) v `~/.buttercut/`.
- Vlastní skilly `skills/user-nahrani` (kontrola, nahrání a noční zpracování záběrů z P7), `skills/user-otazky` (třídění podle otázek a kontrola střihu) a `skills/user-color` (barvy).
- Úsporné skilly `caveman` (stručné odpovědi) a `ponytail` (méně kódu) v `~/.claude/skills/`. Claude je používá sám. Když chcete delší vysvětlení, řekněte „vysvětli normálně“.
- Agenti v `.claude/agents/`.
- Pravidla pro Clauda v `CLAUDE.local.md`. Tam můžete dopsat, co má Claude vědět vždy.

## 9. Co přijde později

- **Ovládání Premiere přímo z Clauda** (Premiere MCP): Claude by stříhal rovnou v otevřeném projektu, bez importu XML.
- **Animované outro „have AI nice day“** jako grafika (HyperFrames nebo After Effects).
- **Style sheet z referenčních reelů**: Claude stáhne vzorová videa a odvodí z nich tempo střihu, délky záběrů a barvy.

Stačí říct, které z toho chcete jako první.

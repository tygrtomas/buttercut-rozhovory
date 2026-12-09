# Rozhovory: nadstavba ButterCutu pro culling rozhovorů

Soukromé repo. Skilly, agenti a pravidla, díky kterým se Claude Code v ButterCutu chová u všech stejně: vyčistí a roztřídí rozhovorové klipy podle otázek a umí rozdělit práci mezi víc Maců (den 1, den 2) s koordinátorem.

Patří sem jen nastavení. Záběry, přepisy a knihovny sem nepatří a nikdy se nenahrávají. Výjimka: hotové střihy (YAML, XML, report) jako předávka mezi dny.

## Instalace na novém Macu (jednou)

**Nejrychlejší:** celý text z `PROMPT_INSTALACE.md` vlož do Claude Code (v jakékoli složce). Claude projde kroky níže sám a zeptá se jen na přihlášení, disk a jméno.

Potřebuješ Claude Code (aplikace Claude, záložka Code) a účet na GitHubu s přístupem k tomuto repu.

1. **ButterCut:** stáhni ho do složky, kde budeš pracovat (např. `~/Desktop/ButterCut`):
   ```bash
   git clone https://github.com/barefootford/buttercut.git ~/Desktop/ButterCut
   ```
2. **GitHub CLI (`gh`):** když ho nemáš, v Claude Code v té složce řekni „nainstaluj gh bez Homebrew a sudo“. Pak:
   ```bash
   gh auth login
   ```
   ```bash
   gh auth setup-git
   ```
3. **Toto repo do ButterCutu:**
   ```bash
   cd ~/Desktop/ButterCut && gh repo clone tygrtomas/buttercut-rozhovory rozhovory
   ```
4. **Napojení:**
   ```bash
   cd ~/Desktop/ButterCut && rozhovory/instaluj.sh
   ```
5. Otevři složku ButterCutu v Claude Code a řekni:
   - „set up my mac“ (FFmpeg, WhisperX, Ruby, Python),
   - „vyplň Tento počítač v CLAUDE.local.md“ (jméno, název SSD se záběry, Mac, střižna, nebo „bez střižny“).
6. Začni novou konverzaci. Návod pro práci je v `NAVOD.md`.

**Aktualizace:** `git -C rozhovory pull` a pak znovu `rozhovory/instaluj.sh`.

## Práce ve dvou (den 1 / den 2)

Každý zpracovává svůj den na svém Macu a svém SSD. Agenti si posílají krátké stavové zprávy přes GitHub issue v tomto repu. Koordinátor hlídá otázky a stav dnů a na konci spojí výstupy.

- **Koordinátor:** v ButterCutu otevři novou konverzaci a napiš: „jsi koordinátor projektu rozhovory-prosinec“.
- **Den 1 / den 2:** ve své konverzaci napiš: „jsi den 2 projektu rozhovory-prosinec, záběry jsou v /Volumes/<SSD>/<složka>“.

Dál to vede skill `user-koordinace`: společný seznam otázek, nahrání, třídění, schválení, vyřezání klipů a předávka. Každý schvaluje storyboard svého dne sám. Přes Remote Control můžete své session sledovat a ovládat z telefonu.

**Výstup:** klipy ve složkách podle otázek na SSD každého dne. Názvy souborů obsahují „Den 1“ / „Den 2“, takže složky obou dnů jde slít do jedné bez přepisování. Kdo má střižnu, dostane navíc jedno spojené XML.

## Co je uvnitř

| Složka | Co to je |
|---|---|
| `skills/user-nahrani` | nahrání záběrů ze SSD, noční zpracování (`nocni.rb`) |
| `skills/user-otazky` | třídění podle otázek, stavba a kontrola střihu, vyřezání klipů (`rozdel.rb`), spojení dnů (`spoj_dny.rb`) |
| `skills/user-koordinace` | role, zprávy a předávka mezi Macy (`koordinace.rb`) |
| `skills/user-color` | LUTy pro S-Log3, měření expozice a WB, náhledy |
| `agents/` | Třídič, Kontrolor, Kolorista |
| `claude-skills/` | úsporné skilly `caveman` a `ponytail` (do `~/.claude/skills`) |
| `PRAVIDLA.md` | společná pravidla, načítá je `CLAUDE.local.md` |
| `sablony/` | vzor `CLAUDE.local.md` a `settings.yaml` |
| `projekty/` | otázky a předávky jednotlivých projektů (zakládá koordinátor) |

Testy (ze složky ButterCutu):

```bash
bundle exec rspec skills/user-otazky/ skills/user-nahrani/ skills/user-koordinace/
```

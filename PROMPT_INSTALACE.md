Nastav mi na tomhle Macu ButterCut s nadstavbou „rozhovory“ od mého bratra Tomáše. Budeme spolu zpracovávat rozhovory, já budu „den 2“. Udělej všechno sám a ptej se mě jen tam, kde to beze mě nejde (přihlášení, výběr disku, moje jméno). Mluv se mnou česky a jednoduše, nejsem programátor. Po každém kroku mi napiš jeden řádek, co je hotové.

1. **Složka:** ButterCut bude v `~/Desktop/ButterCut`. Když už existuje, nic nemaž a zeptej se mě.
2. **Git:** ověř `git --version`. Když chybí, spusť `xcode-select --install`, řekni mi, ať instalaci v okně potvrdím, a počkej, až řeknu hotovo.
3. **ButterCut:** `git clone https://github.com/barefootford/buttercut.git ~/Desktop/ButterCut`
4. **GitHub CLI (`gh`):** když chybí, nainstaluj ho bez sudo. Stáhni oficiální macOS zip z nejnovějšího vydání na https://github.com/cli/cli/releases (podle `uname -m`: arm64, nebo amd64), rozbal ho do dočasné složky a `bin/gh` dej do `~/.local/bin`. Ověř, že `zsh -c 'which gh'` gh najde. Když ne, přidej `~/.local/bin` do PATH v `~/.zshenv`. Mám-li Homebrew, stačí `brew install gh`.
5. **Přihlášení na GitHub:** nemám-li účet, řekni mi, ať si ho založím na github.com, a počkej. Pak mi řekni, ať v Terminálu sám spustím `gh auth login` (vyberu GitHub.com → HTTPS → Login with a web browser). Počkej, až řeknu hotovo. Potom spusť `gh auth setup-git` a ověř `gh auth status`.
6. **Přístup k repu:** repo `tygrtomas/buttercut-rozhovory` je soukromé. Zjisti moje uživatelské jméno (`gh api user -q .login`) a napiš mi ho velkým písmem, ať ho pošlu Tomášovi. Až řeknu, že pozvánka přišla (nebo jestli už čeká), najdi ji přes `gh api user/repository_invitations` a přijmi ji: `gh api -X PATCH user/repository_invitations/<id>`.
7. **Nadstavba:**
   `cd ~/Desktop/ButterCut && gh repo clone tygrtomas/buttercut-rozhovory rozhovory && rozhovory/instaluj.sh`
   Pak si přečti `rozhovory/README.md` a `rozhovory/PRAVIDLA.md`.
8. **Nástroje:** přečti `~/Desktop/ButterCut/skills/setup/SKILL.md` a postupuj podle něj (Ruby, Python, FFmpeg, WhisperX). Když to jde bez sudo, sudo nepoužívej. Model WhisperX je `turbo`. Dlouhá stahování pouštěj na pozadí.
9. **Tento počítač:** v `~/Desktop/ButterCut/CLAUDE.local.md` vyplň sekci „Tento počítač“ (všechno v hranatých závorkách):
   - moje jméno (zeptej se) a že obvykle zpracovávám den 2,
   - SSD se záběry: ukaž mi seznam `/Volumes` a zeptej se, který to je. Zjisti jeho velikost a formát. Disk nepřejmenovávej.
   - Mac: čip, RAM a volné místo (`sysctl`, `df -h`). Do `libraries/settings.yaml` dej `parallel_jobs` 2 při 16 GB RAM, 3 při 32 GB a víc.
   - střižna: najdi v `/Applications` Premiere Pro nebo DaVinci Resolve a zapiš přesný název aplikace. Když tam není, zapiš „bez střižny“ (výstupem jsou stejně roztříděné klipy).
   - nástroje a cesty podle `.buttercut_env`.
10. **Kontrola:** ve složce ButterCutu spusť:
    - `bundle exec rspec skills/user-otazky/ skills/user-nahrani/ skills/user-koordinace/` (musí projít bez chyb),
    - `ruby skills/user-koordinace/koordinace.rb` (musí vypsat nápovědu),
    - `git -C rozhovory pull` (musí projít bez hesla).
    Co selže, oprav. Co opravit nejde, mi přesně popiš.
11. **Konec:** shrň mi v pár bodech, co je hotové a co ne. Pak mi řekni, ať:
    - otevřu **novou konverzaci v Claude Code ve složce `~/Desktop/ButterCut`** (jinak se nenačtou skilly),
    - v ní zapnu Remote Control, ať ji můžu sledovat z telefonu,
    - napíšu: „jsi den 2 projektu <název od Tomáše>, záběry jsou v /Volumes/<SSD>/<složka>“.

Pravidla:
- Záběry na SSD nikdy nekopíruj, nepřesouvej, nepřejmenovávej ani nepřekódovávej.
- Ve složce `rozhovory/` sám nic necommituj ani nepushuj. To dělají skripty až při práci.
- Hesla a přihlašovací kódy zadávám já, ty ne.

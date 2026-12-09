Nastav mi na tomhle Macu ButterCut s nadstavbou „rozhovory“, abych mohl třídit rozhovorové záběry podle otázek. Udělej všechno sám a ptej se mě jen tam, kde to beze mě nejde (přihlášení, výběr složek). Mluv se mnou česky a jednoduše, nejsem programátor. Po každém kroku mi napiš jeden řádek, co je hotové.

1. **Složka:** ButterCut bude v `~/Desktop/ButterCut`. Když už existuje, nic nemaž a zeptej se mě.
2. **Git:** ověř `git --version`. Když chybí, spusť `xcode-select --install`, řekni mi, ať instalaci v okně potvrdím, a počkej, až řeknu hotovo.
3. **ButterCut:** `git clone https://github.com/barefootford/buttercut.git ~/Desktop/ButterCut`
4. **GitHub CLI (`gh`):** když chybí, nainstaluj ho bez sudo. Stáhni oficiální macOS zip z nejnovějšího vydání na https://github.com/cli/cli/releases (podle `uname -m`: arm64, nebo amd64), rozbal ho do dočasné složky a `bin/gh` dej do `~/.local/bin`. Ověř, že `zsh -c 'which gh'` gh najde. Když ne, přidej `~/.local/bin` do PATH v `~/.zshenv`. Mám-li Homebrew, stačí `brew install gh`.
5. **Přihlášení na GitHub:** nemám-li účet, řekni mi, ať si ho založím na github.com, a počkej. Pak mi řekni, ať v Terminálu sám spustím `gh auth login` (vyberu GitHub.com → HTTPS → Login with a web browser). Počkej, až řeknu hotovo. Potom spusť `gh auth setup-git` a ověř `gh auth status`.
6. **Přístup k repu:** repo `tygrtomas/buttercut-rozhovory` je soukromé. Zkus `gh repo view tygrtomas/buttercut-rozhovory`. Když přístup nemám, zjisti moje uživatelské jméno (`gh api user -q .login`) a napiš mi ho, ať o pozvánku požádám. Až řeknu, že pozvánka přišla, najdi ji přes `gh api user/repository_invitations` a přijmi ji: `gh api -X PATCH user/repository_invitations/<id>`.
7. **Nadstavba:**
   `cd ~/Desktop/ButterCut && gh repo clone tygrtomas/buttercut-rozhovory rozhovory && rozhovory/instaluj.sh`
   Pak si přečti `rozhovory/README.md` a `rozhovory/PRAVIDLA.md`.
8. **Nástroje:** přečti `~/Desktop/ButterCut/skills/setup/SKILL.md` a postupuj podle něj (Ruby, Python, FFmpeg, WhisperX). Když to jde bez sudo, sudo nepoužívej. Model WhisperX je `turbo`. Dlouhá stahování pouštěj na pozadí.
9. **Kontrola:** ve složce ButterCutu spusť:
   - `bundle exec rspec skills/user-otazky/ skills/user-nahrani/ skills/user-koordinace/` (musí projít bez chyb),
   - `git -C rozhovory pull` (musí projít bez hesla).
   Co selže, oprav. Co opravit nejde, mi přesně popiš.
10. **Výběr složek:** otevři mi okno pro výběr složky (pokaždé vyčkej, až vyberu):
    - **složka se záběry**, kterou budu třídit: `osascript -e 'POSIX path of (choose folder with prompt "Vyber složku se záběry, které chceš roztřídit")'`,
    - **kam exportovat** roztříděné klipy: `osascript -e 'POSIX path of (choose folder with prompt "Vyber, kam se mají ukládat roztříděné klipy")'`.
    Když se okno neukáže, požádej mě, ať složku přetáhnu do chatu. Když export leží na disku Macu, upozorni mě, že klipy zaberou hodně místa, a nabídni externí disk.
11. **Tento počítač:** v `~/Desktop/ButterCut/CLAUDE.local.md` vyplň sekci „Tento počítač“ (všechno v hranatých závorkách):
    - jméno: podle `id -F`,
    - SSD se záběry: disk, na kterém leží vybraná složka (název, velikost, formát). Disk nepřejmenovávej.
    - Složka se záběry a Export klipů: obě vybrané složky,
    - Mac: čip, RAM a volné místo (`sysctl`, `df -h`). Do `libraries/settings.yaml` dej `parallel_jobs` 2 při 16 GB RAM, 3 při 32 GB a víc.
    - střižna: najdi v `/Applications` Premiere Pro nebo DaVinci Resolve a zapiš přesný název aplikace. Když tam není, zapiš „bez střižny“.
    - nástroje a cesty podle `.buttercut_env`.
12. **Konec:** shrň mi v pár bodech, co je hotové a co ne. Pak mi řekni, ať otevřu **novou konverzaci v Claude Code ve složce `~/Desktop/ButterCut`** (jinak se nenačtou skilly) a napíšu: „roztřiď záběry podle otázek“.

Pravidla:
- Záběry nikdy nekopíruj, nepřesouvej, nepřejmenovávej ani nepřekódovávej.
- Ve složce `rozhovory/` sám nic necommituj ani nepushuj.
- Hesla a přihlašovací kódy zadávám já, ty ne.

@rozhovory/PRAVIDLA.md

# Tento počítač

Platí jen pro tenhle Mac. Při instalaci to vyplní Claude spolu s uživatelem. Hodnoty v hranatých závorkách nahraď.

- Kdo tu pracuje: [jméno]
- SSD se záběry: `/Volumes/[NÁZEV]` ([velikost], [exFAT/APFS]). Disk nepřejmenovávat.
- Složka se záběry: `[cesta]`. Odsud se nahrává, když uživatel neřekne jinou.
- Export klipů: `[cesta]`. Sem `rozdel.rb` ukládá roztříděné klipy (podsložka `<knihovna> klipy`). Nikdy ne na disk Macu.
- Mac: [čip], [RAM] GB RAM, volno na disku ~[X] GB. `parallel_jobs` v `libraries/settings.yaml`: 2 při 16 GB, 3 při 32 GB a víc.
- Střižna: [Premiere Pro / DaVinci Resolve / bez střižny]. Otevírat přes `open -a "[přesný název aplikace]" <xml>`.
- Nástroje: Ruby a Python podle `.buttercut_env`. Neinteraktivní shell spouštěj přes `zsh -c '…'`.

---
name: user-color
description: Color grading záběrů ze Sony A7 IV (S-Log3 / S-Gamut3.Cine) pro Premiere. Vyrobí LUTy (převod do Rec.709 + look), změří expozici a vyvážení bílé každého klipu, udělá náhledy před/po a doporučí hodnoty pro Lumetri. Použij, když uživatel chce „barvy“, „color grading“, „LUT“, „sjednotit barvy“, „převést log“ nebo „aby to nebylo šedé“.
---

# Skill: Barvy (S-Log3 → Rec.709)

Záběry jsou v S-Log3, takže bez úpravy vypadají šedě a ploše. Barvy dělej **po** culllingu, jen na klipech, které jsou v hrubém střihu. Mluv česky a jako kolorista.

Nástroje leží ve `skills/user-color/` a jsou v čistém Pythonu (spouštěj přes `python3`). Výstupy patří do `libraries/<lib>/color/`.

## 1. LUTy

```bash
C=libraries/<lib>/color
for look in neutral clean warm teal-orange contrast; do
  python3 skills/user-color/make_lut.py --look $look --out $C/slog3_$look.cube
done
python3 skills/user-color/make_lut.py --look clean --no-convert --out $C/look_clean.cube
```

- `slog3_<look>.cube`: převod z logu a look v jednom. Patří na adjustment layer nebo do Lumetri → Basic → Input LUT.
- `look_<look>.cube`: jen look. Použij ho, když Premiere převádí log sám (Lumetri → Settings / Project Settings → Color → **Auto Detect Log Video**). Pak patří do Lumetri → Creative → Look.
- Looky: `neutral` (čistý převod), `clean` (jemný kontrast, korporát), `warm`, `teal-orange`, `contrast`.

## 2. Měření klipů

```bash
python3 skills/user-color/analyze.py $C/slog3_neutral.cube <cesty ke klipům…> --json $C/report.json
```

Na každém klipu měří 3 snímky (10/50/90 %) po převodu. Vrátí doporučení:
- `exposure_stops`: korekce expozice v EV (Lumetri Exposure ≈ stejné číslo),
- `temperature_hint` / `tint_hint`: posun Temperature/Tint (záporná teplota = ochladit),
- `warnings`: přepaly, slité stíny, silná pod- nebo přeexpozice.

Jsou to výchozí hodnoty pro koloristu, ne finální grade. Cesty ke klipům najdeš ve shrnutí knihovny (`library.rb <lib> summary`), případně agent `user-kolorista` vezme celou knihovnu.

## 3. Náhledy ke schválení

```bash
python3 skills/user-color/preview.py --luts $C/slog3_neutral.cube $C/slog3_clean.cube $C/slog3_warm.cube \
  $C/slog3_teal-orange.cube $C/slog3_contrast.cube --out $C/nahledy <klipy…>
open $C/nahledy/nahled.html
```

Ukaž uživateli stránku a nech ho vybrat look. Bez výběru nic neaplikuj.

## 4. Korekční LUT pro jednotlivý klip (volitelné)

Když klip výrazně uhýbá a uživatel nechce ladit Lumetri ručně:

```bash
python3 skills/user-color/make_lut.py --look clean --exposure 0.4 --temp -12 --out $C/C4805_clean.cube
```

## 5. Postup v Premiere (řekni uživateli)

1. Nad hrubý střih dej **Adjustment Layer** přes celou délku.
2. Lumetri Color → Basic Correction → Input LUT → vyber zvolený `slog3_<look>.cube`.
   - Druhá možnost: zapni Auto Detect Log Video a na adjustment layer dej `look_<look>.cube` do Creative → Look.
3. Na klipy, kde to report doporučuje, přidej Lumetri přímo na klip (Exposure, Temperature, Tint).
4. Zkontroluj Lumetri Scopes (Waveform): pleť ~60–70 IRE, nic nad 100.

## Pravidla

- Zdrojová videa nikdy nepřekódovávej. Všechno dělá Premiere živě přes LUT.
- Testy: `python3 -m unittest discover -s skills/user-color -p 'test_*.py'`

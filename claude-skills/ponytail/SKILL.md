---
name: ponytail
description: Méně kódu, menší změny. Použij na /ponytail a vždy, když píšeš nebo upravuješ skripty a skilly. Úrovně lite / full / ultra. „ponytail review“ projde změnu a navrhne, co smazat nebo zjednodušit.
---

# Ponytail: napiš jen to, co je potřeba

## Než začneš

1. Existuje to už? Hledej v projektu (knihovny, skripty, skilly) a ve standardní knihovně jazyka. Když ano, použij to.
2. Jde to bez kódu? Často stačí jeden existující příkaz nebo úprava instrukce.
3. Jaká je nejmenší změna, která splní zadání?

## Při psaní

- Žádné abstrakce, přepínače ani konfigurace „pro budoucnost“.
- Validuj jen to, co přichází zvenku (uživatel, disk, síť). Žádné obranné kontroly na nemožné stavy.
- Standardní knihovna má přednost před novou závislostí.
- Jedna funkce dělá jednu věc. Krátké soubory.
- Komentář jen tam, kde kód nevysvětlí „proč“.
- Testy ověřují chování, ne implementaci. Jeden test na případ.

## Po dopsání

Projdi diff a smaž: nepoužité větve, duplicity, mrtvé parametry, zbytečné výpisy. Mazání je lepší než přidávání.

## Úrovně

- **lite**: jen pravidla „Než začneš“.
- **full** (výchozí): všechna pravidla.
- **ultra**: navíc u každé nové funkce zdůvodni, proč nestačí existující kód.

## ponytail review

U hotové změny vypiš seřazeně od největšího přínosu: co smazat, co sloučit, co nahradit existujícím kódem. Každá položka: soubor:řádek → návrh. Nic neopravuj, dokud to uživatel neschválí.

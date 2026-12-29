# Jak se HPA testuje

Repo nemá automatické (unit) testy. Změny se ověřují takhle:

## 1. Syntaxe (kdekoli, i bez Macu)

```bash
pip install tree-sitter tree-sitter-swift
python3 tools/check_syntax.py
```

Najde jen chyby zápisu. Typy, SwiftUI ani chování nekontroluje.

## 2. Sestavení na macOS

Workflow `.github/workflows/build.yml` pro každý pull request spustí
`build_app.sh` na macOS (arm64), ověří podpis a uloží `HPA.zip` jako artefakt.
Lokálně na Macu totéž udělá `./build_app.sh`, případně `./install_app.sh`,
který appku i nainstaluje.

Sestavení potvrdí, že se kód zkompiluje. Neříká nic o tom, jak se appka chová.

## 3. Ruční kontrola v appce

### Krácení odměny za chybějící hodiny (1.4.5)

Výchozí nastavení: 129 h, základní částka 92 720 Kč, měsíc od září 2026.
Vzorec: `chybějící hodiny × 92 720 / 129`, zaokrouhleno na celé koruny.

| Hodin v DL | Chybí | Krácení |
|---|---|---|
| 129 | 0 | tlačítko se neukáže |
| 128 | 1 | −719 Kč |
| 127 | 2 | −1438 Kč |
| 120 | 9 | −6469 Kč |

Hodnoty v tabulce jsou spočítané ze vzorce mimo appku. V appce zkontroluj:

- Tlačítko „Pokrátit odměnu o X h“ je jen v DL, v OL ne.
- Po kliknutí je ve Fakturaci za stejný měsíc řádek „Krácení“ a nižší „Celkem“.
- „Zrušit krácení“ vrátí plnou částku, z DL i z Fakturace.
- Po změně hodin v DL se krácení přepočítá.
- Krácení zůstane uložené i po restartu a starší měsíce se načtou beze změny.
- Měsíce před zářím 2026 se počítají do 128 h.
- Potvrzovací dialog před vytvořením faktury ukazuje sníženou částku. Pro
  zkoušku ho zruš: potvrzení vytvoří skutečnou fakturu ve Fakturoidu.

## Release

1. Zvyš verzi v `Info.plist` a slouč pull request do `main`.
2. Pushni tag `vX.Y.Z` na `main`. Workflow `release.yml` appku sestaví a založí
   koncept releasu s `HPA-vX.Y.Z.zip`.
3. Doplň popis změn a koncept zveřejni. Od té chvíle ho nabídne updater v appce.

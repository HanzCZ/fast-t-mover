# Jak se HPA testuje

Změny se ověřují takhle:

## 1. Syntaxe (kdekoli, i bez Macu)

```bash
pip install tree-sitter tree-sitter-swift
python3 tools/check_syntax.py
```

Najde jen chyby zápisu. Typy, SwiftUI ani chování nekontroluje.

## 2. Automatické testy a sestavení na macOS

`swift test` (`Tests/HPATests`) ověřuje výpočet krácení, kontrolu DL proti
faktuře a načtení starších uložených měsíců.

Workflow `.github/workflows/build.yml` pro každý pull request spustí
testy a `build_app.sh` na macOS (stroj s Intelem, appka pro arm64), ověří podpis a uloží `HPA.zip` jako artefakt.
Lokálně na Macu totéž udělá `./build_app.sh`, případně `./install_app.sh`,
který appku i nainstaluje.

Okna, tlačítka a odeslání do Fakturoidu tím ověřené nejsou.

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

Výpočet hlídají testy. V appce zkontroluj:

- Tlačítko na krácení je v DL a ve Fakturaci, v OL ne.
- Po kliknutí je ve Fakturaci za stejný měsíc řádek „Krácení“ a nižší „Celkem“.
- „Zrušit krácení“ vrátí plnou částku, z DL i z Fakturace.
- Po změně hodin v DL se krácení přepočítá.
- Krácení zůstane uložené i po restartu a starší měsíce se načtou beze změny.
- Měsíce před zářím 2026 se počítají do 128 h.
- Potvrzovací dialog před vytvořením faktury ukazuje sníženou částku. Pro
  zkoušku ho zruš: potvrzení vytvoří skutečnou fakturu ve Fakturoidu.

### Kontrola DL proti faktuře (1.4.5)

- Po „Najít / vytvořit fakturu“ se pod fakturou ukáže, jestli částka odpovídá
  hodinám v DL. Paušál Claude max/pro se odečte, vícepráce se nepočítají.
- „Poslat DL + fakturu“ při neshodě ukáže obě částky a zeptá se, jestli
  pokračovat.

## Release

1. Zvyš verzi v `Info.plist` a slouč pull request do `main`.
2. Na GitHubu v Actions spusť workflow Release na `main`. Otestuje a sestaví
   appku a založí koncept releasu s `HPA-vX.Y.Z.zip`.
3. Doplň popis změn a koncept zveřejni. Tím vznikne tag a updater v appce
   začne novou verzi nabízet.

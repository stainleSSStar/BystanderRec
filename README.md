# BystanderRec

Polski miernik obrazen i leczenia do **World of Warcraft Wrath of the Lich King 3.3.5a** (build 12340), w czarnym stylu inspirowanym Recountem. Liczy ciebie, grupe i caly rajd, a przy okazji naprawia zacinajacy sie combat log.

**[Pobierz dodatek z najnowszego wydania](https://github.com/stainleSSStar/BystanderRec/releases/latest)** / [Instrukcja](BystanderRec/README.txt) / [Kod Lua](BystanderRec)

![Okno szczegolow, okno glowne i okno raportu](docs/podglad.png)

*Podglad wygenerowany poza gra z danych testowych. W kliencie wyglad moze sie nieco roznic.*

> **Stan:** dodatek przechodzi testy na atrapie API 3.3.5a, ale nie byl jeszcze szerzej sprawdzony w prawdziwym kliencie. Bledy zglaszaj w [Issues](https://github.com/stainleSSStar/BystanderRec/issues), najlepiej z trescia bledu Lua (`/console scriptErrors 1`).

## Instalacja

1. Zamknij gre. W sekcji **Assets** wydania pobierz paczke z koncowka `-3.3.5a.zip`.
2. Wypakuj folder `BystanderRec` do `Interface/AddOns` w katalogu gry. Przy aktualizacji zastap stary folder.
3. Sprawdz, czy istnieje plik `Interface/AddOns/BystanderRec/BystanderRec.toc`. Nie zmieniaj nazwy folderu.
4. Wylacz Recounta, Skade i inne dodatki naprawiajace combat log.
5. W grze wpisz `/brec test`, aby zobaczyc okno z przykladowymi danymi.

Jesli pobierasz cale repozytorium przez **Code -> Download ZIP**, skopiuj do gry tylko wewnetrzny folder [BystanderRec](BystanderRec).

## Co potrafi

- **Tryby:** obrazenia, DPS, obrazenia wg celu, leczenie i tarcze, HPS, nadmiar leczenia, otrzymane obrazenia, smierci, przerwane czary, rozproszenia.
- **Walki:** biezaca, calosc i 15 ostatnich, z nazwami bossow. Dane zostaja po wylogowaniu.
- **Szczegoly:** lewy klik na graczu pokazuje jego czary, wykresy i tabele trafien, a w trybie smierci ostatnie ciosy.
- **Pety i totemy:** doliczane do wlasciciela albo pokazywane osobno (Opcje).
- **Raport:** say, grupa, rajd, pole bitwy, gildia, oficerowie, szept po nicku lub do celu oraz wlasne kanaly.
- **Naprawa combat loga:** gdy grupa walczy, a log milczy, dodatek sam go odblokowuje.

## Komendy

| Komenda | Dzialanie |
| --- | --- |
| `/brec` | Pokaz lub ukryj okno |
| `/brec test` | Dane testowe |
| `/brec raport` | Okno raportu |
| `/brec reset` | Wyczysc dane |
| `/brec napraw` | Recznie odblokuj combat log |
| `/brec status` | Stan naprawy loga |
| `/brec pozycja` | Przywroc uklad okna |
| `/brec pomoc` | Lista komend |

## Ograniczenia

- Tarcze (Power Word: Shield, Divine Aegis itd.) to szacunek. Log 3.3.5 nie podaje, czyja tarcza pochlonela cios.
- Dodatek widzi tylko to, co klient dostaje w zasiegu combat loga.

## Testy

```
pip install lupa
python tests/run.py
```

# BystanderRec

## Wspolne pryzmatyczne motywy okien

Trzy identyczne motywy sa dostepne we wszystkich osmiu dodatkach Bystander: **Pryzmat: Aurora**, **Pryzmat: Orbity**, **Pryzmat: Fala**. Maja zaokraglone wielokolorowe ramki, gladkie ciemne tlo i pasujace panele konfiguracji, menu, przyciski, pola oraz przelaczniki.

Wybor: `/brec opcje -> Okno -> Motyw`. Pierwsze trzy klikniecia po klasycznym motywie wybieraja Aurore, Orbity i Fale. Lacznie jest 49 motywow; poprzednie pozostaly dostepne. Kazdy addon zapisuje wybor osobno: ustaw te sama nazwe w pozostalych, aby ujednolicic UI. Po podmianie folderow uruchom klienta gry od nowa, aby wczytal nowe tekstury.

[Podglad trzech motywow okien](docs/prism-windows.png), renderowany poza gra z prawdziwych ramek dodatku. Testy funkcjonalne i `python tests/test_prism_windows.py` sprawdzaja implementacje; wyglad w kliencie gry wymaga jeszcze oceny. `python tools/preview_prism_windows.py` odswieza podglad.

Polski miernik obrazen i leczenia do **World of Warcraft Wrath of the Lich King 3.3.5a** (build 12340), z ustawieniami na miare Recounta, ale we wlasnym stylu. Liczy ciebie, grupe i caly rajd, a przy okazji naprawia zacinajacy sie combat log.

**[Pobierz dodatek z najnowszego wydania](https://github.com/stainleSSStar/BystanderRec/releases/latest)** / [Instrukcja](BystanderRec/README.txt) / [Kod Lua](BystanderRec)

![Okno glowne, przebieg walki i pytanie o czyszczenie](docs/podglad.png)

![Opcje](docs/opcje.png)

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

- **Tryby:** obrazenia, DPS, obrazenia wg celu, leczenie i tarcze, HPS, nadmiar leczenia, otrzymane obrazenia, smierci, przerwane czary, rozproszenia, tarcze, otrzymane leczenie, ogien do swoich, zerwana kontrola, wskrzeszenia, odzyskana mana, czas dotow i hotow, aktywnosc.
- **Walki:** biezaca, calosc i do 25 ostatnich, z nazwami bossow. Dane zostaja po wylogowaniu.
- **Szczegoly:** lewy klik na graczu pokazuje jego czary, wykresy i tabele trafien, a w trybie smierci ostatnie ciosy.
- **Pety i totemy:** doliczane do wlasciciela albo pokazywane osobno (Opcje).
- **Raport:** say, grupa, rajd, pole bitwy, gildia, oficerowie, szept po nicku lub do celu oraz wlasne kanaly.
- **Nowa druzyna albo instancja:** dodatek pyta, czy wyczyscic stare dane. Walki stoczone przed odpowiedzia licza sie juz osobno.
- **Wykresy:** przebieg walki gracza (Shift + klik) i na zywo: DPS, HPS, obrywanie, leczenie otrzymane, FPS, opoznienie, lacze albo jeden gracz (Ctrl + klik).
- **Opcje:** kogo liczyc i pokazywac, w jakich miejscach, kiedy kasowac, przyciski, paski, napisy, czcionki, tekstury, kolory klas i okien.
- **Naprawa combat loga:** gdy grupa walczy, a log milczy, dodatek sam go odblokowuje.

## Komendy

| Komenda | Dzialanie |
| --- | --- |
| `/brec` | Pokaz lub ukryj okno |
| `/brec test` | Dane testowe |
| `/brec opcje` | Ustawienia |
| `/brec pauza` | Wstrzymaj albo wznow liczenie |
| `/brec raport` | Okno raportu |
| `/brec reset` | Wyczysc dane |
| `/brec napraw` | Recznie odblokuj combat log |
| `/brec status` | Stan naprawy loga |
| `/brec pozycja` | Przywroc uklad okna |
| `/brec pomoc` | Lista komend |

## Ograniczenia

- Tarcze (Power Word: Shield, Divine Aegis itd.) to szacunek. Log 3.3.5 nie podaje, czyja tarcza pochlonela cios.
- Czas dzialania dotow i hotow jest liczony z ich tykniec, wiec efekty bez tykniec nie sa widoczne.
- Dodatek widzi tylko to, co klient dostaje w zasiegu combat loga.

## Zmiany w 1.4.1

- Naprawione: po schowaniu interfejsu (Alt+Z, mapa na caly ekran) wykres na zywo jednego gracza pokazywal obrazenia calego rajdu.
- Naprawione: po tym samym otwarte wykresy na zywo nie wracaly po zalogowaniu.
- Naprawione: ostatnie ciosy mobow zostawaly w pamieci do konca sesji.

## Zmiany w 1.4.0

- Naprawione: po wejsciu z inna druzyna do drugiego lochu nie bylo pytania o czyszczenie i zostawaly stare dane.
- Nowe okno opcji, dodatkowe tryby, wykresy, suwak przewijania i 10 tekstur paska.
- Nowy wyglad okien: ciemna stal z czerwona krawedzia, wspolny dla wszystkich dodatkow Bystander.

## Testy

```
pip install lupa pillow numpy
python tests/run.py
python tools/preview.py
```

## Motywy okien

W opcjach dodatku jest pozycja **Motyw**. Klikniecie przechodzi miedzy 49 motywami okien:
klasyczna stal z czerwienia, 25 neonowych (m.in. Cyjan, Roz, Limonka, Fiolet, Bursztyn, Lod,
Magneta, Szmaragd, Turkus, Lawenda, Slonce, Plomien) oraz 20 cyberowych (Matrix, Terminal,
Glitch, Hologram, VHS, Laser, Chrom, Neon Noir, Firewall, Darknet, Binarny, Arcade, Synteza,
Netrunner, Kwant, Wirus, Protokol, Implant, Nadzor, Piksel). Motyw zmienia tlo okien, ramki,
belke tytulowa, przyciski, pola wyboru i kolor prefiksu czatu; wybor zapisuje sie w ustawieniach.

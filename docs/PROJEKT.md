# Projekt gry

**Cel:** hobbystyczna gra na Androida i nauka Godota. Bez reklam i płatności.

## Zasady

- **Start:** pusta mapa Skołyszyna i gotówka. Tryb spokojny: 60 000 zł, bez przegranej, gmina dopłaca, gdy firma utknie. Tryb trudny: 35 000 zł, bankructwo po 3 miesiącach długu poniżej -20 000 zł.
- **Sieć:** HUB → POP → splittery 1:8 (10,5 dB) i 1:16 (13,8 dB) → budynki. Budżet 28 dB, kabel 0,35 dB/km, spaw 0,1 dB co 500 m, złącze 0,5 dB. POP odnawia sygnał.
- **Mufa:** wisi tylko na istniejącym słupie. Gracz wybiera splitter 1:8 albo 1:16 i może go później wymienić.
- **Blok:** jeden kabel do piwnicy, szafa serwerowa (8, 16, 32 porty…), mieszkania podłączane po kolei. Druga linia jest zapasowa.
- **Firmy i zakłady:** zwykły cennik plus 23% VAT.
- **Słupy:** OpenStreetMap, BDOT10k (linie średniego napięcia, transformatory) i słupy znalezione po cieniach na ortofotomapie, zebrane w `tools/data/slupy.json` (skopiować do katalogu źródłowego przed `build_map.py`). Reszta przy drogach jest przybliżona.
- **Dachy i drzewa:** `tools/read_photos.py` czyta je z arkuszy ortofotomapy.
- **Prawdziwe domy (Skołyszyn):** `tools/read_roofs.py` czyta z chmury punktów GUGiK (LAZ, 2023) wysokości i połacie dachów, `tools/art/domy.py` buduje z nich modele i renderuje je w Blenderze (działa też na komputerze z kartą graficzną), a `tools/art/pack_domy.py` składa strony `data/art/domy*.png`. Budynki bez pomiaru dostają zwykły model.
- **Grafika:** `tools/art/atlas.py` renderuje modele w Blenderze (`pip install bpy`), `tools/art/pack.py` składa je w `data/art/atlas.png`. Gra dobiera model do prostokąta budynku w `view/sprites.gd`, a kolor dachu i ścian nakłada `view/map.gdshader`.
- **Budynki:** funkcje z ewidencji (EGiB), usługi z OpenStreetMap, poprawki potwierdzone przez mieszkańca w `tools/build_map.py`.
- **Trasy:** po słupach (tanie, wrażliwe na wiatr i śnieg) albo w ziemi (drogie, wrażliwe na koparki). Wzdłuż dróg publicznych bez pytania. Przez prywatną działkę potrzebna jest zgoda.
- **Odmowa:** ponowna prośba po czasie, odszkodowanie, darmowy internet na 6 miesięcy albo obejście. Filtr **Zgody** koloruje działki: zielony to zgoda, czerwony odmowa, a na planowanej trasie żółty oznacza, że trzeba zapytać.
- **Ekipy:** słupowa, ziemna i serwisowa. Dyspozytor od poziomu 5 sam wysyła serwis.
- **Awarie:** koparka, zerwana linia, śnieżyca, kuna, przeciążenie. Naprawa albo przekierowanie na linię zapasową.
- **Pakiety:** 49, 59, 69 i 99 zł, odblokowywane poziomami. Miesiąc w grze trwa 2,5 minuty.
- **Czas:** gra toczy się tylko wtedy, gdy jest włączona. Nie ma przychodu ani awarii offline.
- **Sygnał:** do domu dochodzi pełna strata splittera (`SPLIT_LOSS`), a na przelocie do następnej mufy tylko `CHAIN_LOSS`, więc działa 4-6 muf z rzędu. POP wzmacnia bez kabla wszystkie mufy w promieniu `POP_RANGE_M`.
- **Zgłoszenia:** limit 2 + poziom/2, w 80% z okolicy muf z wolnymi portami.
- **Kable:** dotknięcie kabla otwiera kartę z usunięciem i przebudową. Zwrot to połowa kosztu, a za kabel przed startem prac całość. Przebudowany kabel powstaje obok starego (`replaces`) i zastępuje go po ukończeniu, bez zajmowania drugiego portu.
- **Duzi klienci:** `core/contracts.gd`. Miejsca z mapy proponują umowy na 12 miesięcy z własnym kablem. Część wymaga linii zapasowej (bez niej płaci połowę). Kary tylko w trybie trudnym.
- **Tempo:** `Balance.TIME_SCALE` skaluje czas gry przy prędkości 1x i 2x.
- **Monterzy:** `core/staff.gd`. Każda ekipa to osoba ze zmyślonym nazwiskiem, cechą i doświadczeniem (5 poziomów, +12% tempa i +10 zł płacy na poziom). Ulubione imiona autora są w `FAVORITE`.
- **Telewizja i telefon:** `core/services.gd`, ceny w `Balance.SERVICES` wzorowane na publicznym cenniku lokalnego dostawcy (TV 35/69/85 zł, telefon 5/20/50 zł, sprawdzone 24.12.2026). Klienci domawiają usługi sami, zależnie od zadowolenia.
- **Osiągnięcia i cel:** `core/achievements.gd`. Cel gry to 10 klientów w każdym z 9 obszarów, potem podsumowanie i dalsza gra.
- **Obszary:** 9, od Skołyszyna do Jasła, odblokowywane za opłatą.

## Aktualizacje: rozważone sposoby

- **Paczka danych PCK (wybrane):** gra sama pobiera skrypty i mapy, bez ponownej instalacji.
- **Pełny APK za każdym razem:** prostsze, ale wymaga ręcznej instalacji.

Paczka ma sprawdzaną sumę SHA-256 i pochodzi tylko z tego repozytorium. Jeśli gra po aktualizacji nie wystartuje, następny start wraca do poprzedniej wersji i pomija tę paczkę.

Zmiana w `boot/`, `project.godot`, uprawnieniach lub wersji silnika wymaga nowego APK. Trzeba wtedy podnieść `min_apk` w `release.json` do numeru nowego wydania.

## Praca przy ciężkich zadaniach

Autor chce, żeby przy długich obliczeniach (render w Blenderze, przetwarzanie dużych map) proponować jego komputer: Windows, i5-11600K, 32 GB RAM, RTX 5060 Ti, zainstalowany Blender. Sprawdzony sposób: paczka zip z plikiem `START.bat` (wzór w `tools/art/START.bat`), rozpakowana w Pobranych, a wynik wraca jako `wynik.zip` w tym samym folderze. Skrypt pokazuje procenty i czas do końca. Przy małych obrazkach warto uruchomić kilka procesów Blendera naraz, bo wąskim gardłem jest procesor.

## Skołyszyn od nowa (id 12)

- `tools/clean_roofs.py` układa dachy z czystych brył na podstawie pomiaru, a domy bez pomiaru odtwarza z obrysu.
- `tools/art/miejsca.py` to modele ważnych miejsc na wymiar. Render: `tools/art/jaslo/domy.py` (najszybciej na karcie graficznej).
- `tools/detail_sk.py` uruchamia się po `build_map.py`. Dopisuje do kafli nawierzchnie i stadion z ortofotomapy, ogrodzenia i ogródki oraz usuwa zbędne słupy. Położenie nawierzchni jest prawdziwe, ogrodzenia i ogródki są zmyślone.
- `JobManager.workload()` liczy kolejkę ekip; próg przeciążenia jest w `balance.gd`.

## Słupy gracza (id 13)

- `simulation.gd`: `poles`, `place_pole()`, `remove_pole()`, `pole_problem()`. Budowa to zlecenie `pole` ekipy ziemnej.
- `map_data.own_poles` to gotowe słupy gracza. Korzystają z nich `nearest_pole()`, `poles_near_path()` i planer tras.
- `since` w rekordzie słupa: z nowego słupa korzystają tylko kable zbudowane po nim.

## Konkurencja, wiązki, domy z okolicy (id 15-17)

- `core/rival.gd`: TurboKret, tylko tryb trudny. Stałe `RIVAL_*` w `balance.gd`.
- `network_view._update_lanes()`: kable biegnące razem dostają pasy, `bundles` opisuje wiązki.
- `tools/art/pack_near.py` pakuje domy Jasła po jednym pliku na kafel (`data/art/near`). `map_view.gd` doczytuje je tylko dla oglądanej okolicy (`MAX_ART`).

## Prawdziwe wsie i nowe budowy (id 18)

- Kolejność dla nowego obszaru: `build_map.py`, `read_photos.py` (zmienna `FOTO`), `photo_patch.py`, `detail_sk.py` (zmienna `REGIONY`), `read_roofs.py`, `clean_roofs.py`, render, `lots.py`, `pack_near.py`.
- `core/homes.gd`: budowy nowych domów. Stałe `HOME_*` w `balance.gd`. Etapy trzyma `map_data.sites`, a gotowy dom trafia do `map_data.clients` z polem `lot`.
- `data/map/lots.bin` (z `tools/lots.py`) to wybrane puste działki. Nie wolno usuwać z niego wpisów, bo korzystają z nich zapisy graczy.
- Obrazek domu ma numer działki, fundamenty numer + 1, mury numer + 2.
- Do domu z polem `lot` wchodzi tylko kabel w ziemi: pilnują tego `simulation.buried_only()` i `game._variants()`.

## Życie na mapie, osiedla i bloki (id 19)

- `view/traffic.gd`: auta i pociąg, sam wygląd. Obrazki: `tools/art/pojazdy.py` (`ruch.png`, `ruch.json`). Tory, stacje i przejazdy: `tools/rail.py` (`rail.bin`). Po zmianie `roads.bin` trzeba uruchomić `rail.py` jeszcze raz, bo przejazdy trzymają numery dróg.
- Dym: `view/smoke.gdshader`, położenie kominów dopisuje `tools/art/kominy.py`. Uruchamiać po każdym `pack_near.py`.
- Osiedla i bloki to wpisy w `lots.bin` z polami `rodzaj` i `grupa`. Szanse i czasy: `HOME_*`, `ESTATE_*`, `BLOCK_*` w `balance.gd`, podane w prawdziwych sekundach przy prędkości 1x.
- Wyłącznik: `config.life`.

## Ważne miejsca we wsiach (id 20)

- `tools/art/miejsca2.py`: modele i spis `WSIE` (id budynku, model, wariant). `wpis()` zamienia pomiar budynku na wpis do renderu. Zdjęcia z Wikimedia Commons służyły tylko do obejrzenia, żadne nie jest w grze.
- Paczka do renderu musi zawierać też `miejsca2.py`.

## Jasło i animacje robót (id 21)

- `tools/art/miejsca3.py`: 29 budynków w 27 miejscach, spis `JASLO`. Dane i podgląd jak we wsiach. Dachy mają własne kolory (`dk`), gra ich nie barwi.
- Sąd, policja i straż powstały bez zdjęć (tylko obrys, wysokości i zdjęcie lotnicze), więc elewacje są domyślone.
- `tools/art/praca.py` → `data/art/praca.png/json`: koparka 10 klatek × 16 kierunków, słup 30 klatek, robotnik 6. Rysuje `network_view._draw_work()` od przybliżenia 1.5; dalej widać sam samochód.
- `MapData.cleared` + `chunk_builder._clear_trees()`: drzewa za HUB-em i POP znikają, bo urządzenia są rysowane nad mapą.
- `chunk_builder._sort_wings()`: mały budynek za skrzydłem dużego jest rysowany przed nim.
- `STAFF_LEARN` 0.75 zamiast wyższych progów, żeby nikt nie stracił poziomu.

## Zlecenia specjalne (id 22)

- `core/orders.gd`: najwyżej jedno naraz (`current`), stany `offer` → `work` → `on` (impreza i Wi-Fi). Stałe `ORDER_*` w `balance.gd`, sekundy gry.
- Impreza i Wi-Fi to węzeł CLIENT z ujemnym `ref`, wagą 0 i `big`, więc nie liczy się jako klient. Po imprezie kabel znika, punkt Wi-Fi zostaje w `spots`.
- Zapłata = stawka + koszt robót + VAT. Spóźnienie: w trybie spokojnym połowa, w trudnym nic i −3 zadowolenia.
- Propozycja czeka, aż nie ma ofert firm, wydarzenia, przeciążonych ekip ani więcej niż jednej awarii.
- `tools/art/zlecenia.py` → `data/art/zlecenia.png/json` (scena, punkt Wi-Fi).
- Firmy nie mają już pola `backup`; stare zapisy z tym polem działają, pole jest pomijane.
- Krótki test dotykowy samych zleceń: `ui_play.gd -- <katalog> zlecenia`.

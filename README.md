# FiberGrid

Gra tycoon / idle o budowie sieci światłowodowej na prawdziwej mapie od Skołyszyna do Jasła.
Godot 4.7, GDScript, Android, orientacja pozioma.

## Pobranie

Najnowszy APK jest w zakładce [Releases](https://github.com/Olotosik/FiberGrid/releases/latest).
Gra przy starcie sama sprawdza i pobiera nowe wersje skryptów i mapy. Nowy APK jest potrzebny tylko przy zmianie silnika lub uprawnień.

## Architektura

| Folder | Zawartość |
|---|---|
| `boot/` | Start gry i aktualizacje z GitHuba |
| `core/` | Czysta logika: `network_graph`, `simulation`, `incident_manager`, `save_system`, ekipy, zgody, `balance` |
| `world/` | Dane mapy i wyznaczanie tras po drogach |
| `view/` | Rysowanie: mapa izometryczna, kable, urządzenia, shadery |
| `ui/` | Pasek, karty, znaczniki, ikony |
| `game/` | Scena łącząca logikę z widokiem, dotyk i narzędzia |
| `data/map/` | Kafle mapy, drogi, odbiorcy, obszary |
| `tests/` | Testy logiki i automatyczna rozgrywka przez interfejs |
| `tools/` | Budowanie mapy i wydań |

`core/` nie zna warstwy `view/` ani `ui/`. Widok czyta stan i słucha sygnałów. Wszystkie liczby do strojenia są w `core/balance.gd`.

Więcej: [uruchomienie i scena testowa](docs/URUCHOMIENIE.md), [klucz podpisu](docs/KLUCZ.md), [projekt gry](docs/PROJEKT.md), [plan iteracji](docs/ITERACJE.md).

## Dane mapy

© autorzy [OpenStreetMap](https://www.openstreetmap.org/copyright), licencja ODbL. Działki: GUGiK, Ewidencja Gruntów i Budynków. Linie energetyczne i transformatory: GUGiK, BDOT10k. Kolory dachów, drzewa i część słupów odczytane z ortofotomapy GUGiK (zdjęcia nie są częścią gry). Bryły domów w Skołyszynie: pomiary LIDAR GUGiK.
Dane są uproszczone, a część słupów uzupełniona wzdłuż dróg. Właściciele działek, ich decyzje i firmy w grze są zmyślone.

Czcionka Barlow Semi Condensed: licencja SIL OFL (`assets/fonts/OFL.txt`).

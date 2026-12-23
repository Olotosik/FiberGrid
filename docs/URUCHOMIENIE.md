# Uruchomienie i scena testowa

1. Pobierz [Godot 4.7](https://godotengine.org/download), wersję standardową, bez .NET.
2. Pobierz repozytorium (zielony przycisk **Code**, potem **Download ZIP** albo GitHub Desktop).
3. W Godocie wybierz **Import** i wskaż `project.godot`.
4. **F5** uruchamia całą grę. **F6** na `game/game.tscn` uruchamia samą scenę gry, bez sprawdzania aktualizacji.

Mysz zastępuje palec, a kółko przybliża mapę.

## Co sprawdzić

| Co | Jak |
|---|---|
| Rysowanie tras | HUB, miejsce przy drodze, **Postaw**. Potem splitter: okno trasy otwiera się samo |
| Statystyki | Przycisk **Statystyki** albo dotknięcie urządzenia lub domu |
| Awaria | Pojawia się najwcześniej po 5 minutach i co najmniej 6 klientach. Dotknij czerwonego znaku |
| Przekierowanie | Połącz kablem dwa działające splittery, a potem poczekaj na awarię |

## Jak podpięta jest scena

`game/game.gd` tworzy w kodzie wszystkie elementy:

    var sim := Simulation.new()          # logika
    sim.world = map                      # dane mapy
    sim.jobs.path_finder = planner.crew_path
    view.setup(map)                      # teren i budynki
    net.setup(sim, map)                  # kable, urządzenia, ekipy
    hud.setup(sim, safe)                 # interfejs

Własna mała scena testowa potrzebuje tylko `Simulation`, `MapData` i `RoutePlanner`. Przykład bez grafiki: `tests/run_tests.gd`.

Szybkie wywołanie awarii z kodu:

    sim.incidents.start_cut(id_krawedzi, "excavator")   # także "line_break", "snowstorm", "marten"

## Testy

    godot --headless --path . -s tests/run_tests.gd
    godot --path . --rendering-driver opengl3 --resolution 1560x720 -s tests/ui_play.gd -- /katalog/na/zrzuty

Drugi test kasuje lokalny zapis gry.

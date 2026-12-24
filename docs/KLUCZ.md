# Klucz podpisu APK

Bez klucza GitHub buduje **FiberGrid Test**, podpisany za każdym razem innym kluczem. Kolejny testowy APK wymaga odinstalowania poprzedniego, a to kasuje zapis. Aktualizacje pobierane w grze działają bez klucza.

Klucz tworzysz raz, na swoim komputerze z Windows.

## Najprościej: jedno polecenie

Otwórz PowerShell (menu Start, wpisz `powershell`) i wklej:

    irm https://raw.githubusercontent.com/Olotosik/FiberGrid/main/docs/klucz.ps1 | iex

[Skrypt](klucz.ps1) tworzy klucz i losowe hasło, zapisuje je w folderze `FiberGrid-klucz` i prowadzi przez dwa wklejenia na GitHubie. Niczego sam nie wysyła. Potem przejdź do punktu 6.

## Ręcznie

1. Zainstaluj [Javę Temurin 17](https://adoptium.net/temurin/releases/?version=17) (plik `.msi`, wszystkie opcje bez zmian).
2. Otwórz **nowe** okno PowerShell i wklej:

       keytool -genkeypair -keystore "$HOME\fibergrid.keystore" -alias fibergrid -keyalg RSA -keysize 2048 -validity 10000 -storetype PKCS12 -dname "CN=FiberGrid"

   Program dwa razy zapyta o nowe hasło. Podczas pisania nic nie widać, to normalne. Użyj co najmniej 12 liter i cyfr, bez polskich znaków i spacji.
3. Skopiuj klucz do schowka:

       [Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\fibergrid.keystore")) | Set-Clipboard

4. Otwórz [nowy sekret](https://github.com/Olotosik/FiberGrid/settings/secrets/actions/new), wpisz nazwę `KEYSTORE_BASE64`, w polu **Secret** wciśnij Ctrl+V i zapisz.
5. Dodaj [drugi sekret](https://github.com/Olotosik/FiberGrid/settings/secrets/actions/new) o nazwie `KEYSTORE_PASSWORD` i wpisz w nim hasło z punktu 2.
6. Uruchom [wydanie](https://github.com/Olotosik/FiberGrid/actions/workflows/release.yml): **Run workflow**. Po kilku minutach w Releases pojawi się `FiberGrid.apk`.

Zrób kopię pliku `fibergrid.keystore` (jest w folderze użytkownika) i zapisz hasło w menedżerze haseł. Utrata klucza oznacza, że nowy APK nie zainstaluje się na starym. Nie wgrywaj klucza do repozytorium i nikomu nie wysyłaj ani klucza, ani hasła.

## Przejście z FiberGrid Test

1. W **FiberGrid Test**: Ustawienia, **Przenieś zapis**, **Kopiuj zapis**.
2. Zainstaluj i otwórz **FiberGrid**: **Mam zapis z innej wersji**, **Wklej zapis**.
3. Sprawdź, czy sieć się zgadza, i dopiero wtedy odinstaluj FiberGrid Test.

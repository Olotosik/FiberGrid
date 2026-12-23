# Klucz podpisu APK

Bez klucza GitHub buduje **FiberGrid Test**, podpisany za każdym razem innym kluczem. Kolejny testowy APK wymaga odinstalowania poprzedniego, a to kasuje zapis. Aktualizacje pobierane w grze działają bez klucza.

Klucz tworzysz raz, na swoim komputerze.

1. Zainstaluj [Javę Temurin 17](https://adoptium.net).
2. Otwórz PowerShell i wklej (program zapyta o nowe hasło):

       keytool -genkeypair -keystore "$HOME\Documents\fibergrid.keystore" -alias fibergrid -keyalg RSA -keysize 2048 -validity 10000 -storetype PKCS12

3. Skopiuj klucz do schowka jako tekst:

       [Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\Documents\fibergrid.keystore")) | Set-Clipboard

4. W repozytorium: **Settings → Secrets and variables → Actions → New repository secret**. Dodaj:
   - `KEYSTORE_BASE64`: wklej zawartość schowka
   - `KEYSTORE_PASSWORD`: hasło z punktu 2
5. **Actions → Wydanie → Run workflow**.

Zrób kopię pliku `fibergrid.keystore` i zapisz hasło w menedżerze haseł. Utrata klucza oznacza, że nowy APK nie zainstaluje się na starym. Nie wgrywaj klucza do repozytorium i nikomu go nie wysyłaj.

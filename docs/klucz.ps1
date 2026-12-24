# Tworzy klucz podpisu FiberGrid na Twoim komputerze i kopiuje go do schowka krok po kroku.
# Niczego nie wysyla: klucz i haslo wklejasz na GitHubie samodzielnie.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'https://github.com/Olotosik/FiberGrid/settings/secrets/actions'
$dir = Join-Path $HOME 'FiberGrid-klucz'
$key = Join-Path $dir 'fibergrid.keystore'
$passFile = Join-Path $dir 'haslo.txt'
New-Item -ItemType Directory -Force $dir | Out-Null

if ((Test-Path $key) -and (Test-Path $passFile)) {
    Write-Host 'Klucz juz istnieje, uzywam go ponownie.' -ForegroundColor Yellow
    $pass = (Get-Content $passFile -Raw).Trim()
} else {
    $tool = Get-Command keytool -ErrorAction SilentlyContinue
    $tmp = $null
    if ($tool) { $keytool = $tool.Source } else {
        Write-Host 'Pobieram Jave (ok. 45 MB, tylko tymczasowo, bez instalacji)...'
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('fibergrid-java-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory $tmp | Out-Null
        $zip = Join-Path $tmp 'java.zip'
        Invoke-WebRequest -UseBasicParsing 'https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jre/hotspot/normal/eclipse' -OutFile $zip
        Expand-Archive $zip $tmp
        $keytool = (Get-ChildItem $tmp -Recurse -Filter 'keytool.exe' | Select-Object -First 1).FullName
        if (-not $keytool) { throw 'Nie udalo sie przygotowac Javy.' }
    }
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $buf = New-Object byte[] 1
    $pass = ''
    while ($pass.Length -lt 24) {
        $rng.GetBytes($buf)
        if ($buf[0] -lt 224) { $pass += $chars[$buf[0] % 56] }
    }
    if (Test-Path $key) { Move-Item $key ($key + '.stary-' + (Get-Date -Format 'yyyyMMddHHmmss')) }
    $env:FIBERGRID_PASS = $pass
    # keytool pisze zwykle komunikaty na wyjscie bledow, wiec o wyniku decyduje kod i plik.
    $ErrorActionPreference = 'Continue'
    & $keytool -genkeypair -keystore $key -alias fibergrid -keyalg RSA -keysize 2048 -validity 10000 -storetype PKCS12 -dname 'CN=FiberGrid' -storepass:env FIBERGRID_PASS 2>&1 | Out-Null
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Remove-Item Env:FIBERGRID_PASS
    if ($tmp) { Remove-Item $tmp -Recurse -Force }
    if ($code -ne 0 -or -not (Test-Path $key)) { throw 'Nie udalo sie utworzyc klucza.' }
    Set-Content $passFile $pass -Encoding ASCII
}

Write-Host ''
Write-Host 'KLUCZ GOTOWY. Zostaly dwa wklejenia na GitHubie.' -ForegroundColor Green
Write-Host ''
Write-Host 'KROK 1 z 2: klucz jest w schowku, otwieram strone.' -ForegroundColor Cyan
Write-Host '  Kliknij pole Value/Secret, wcisnij Ctrl+V i zielony przycisk.'
Set-Clipboard ([Convert]::ToBase64String([IO.File]::ReadAllBytes($key)))
Start-Process "$repo/KEYSTORE_BASE64"
Read-Host 'Zapisane? Wcisnij Enter tutaj' | Out-Null
Write-Host ''
Write-Host 'KROK 2 z 2: haslo jest w schowku, otwieram strone.' -ForegroundColor Cyan
Write-Host '  W polu Name wpisz: KEYSTORE_PASSWORD'
Write-Host '  W polu Secret wcisnij Ctrl+V i kliknij zielony przycisk Add secret.'
Set-Clipboard $pass
Start-Process "$repo/new"
Read-Host 'Zapisane? Wcisnij Enter tutaj' | Out-Null
Set-Clipboard ' '
Write-Host ''
Write-Host "Gotowe. Klucz i haslo sa w folderze: $dir" -ForegroundColor Green
Write-Host 'Skopiuj ten folder w bezpieczne miejsce i nikomu go nie wysylaj.'

# =========================================================================
#  Installerar Kursappen (Docker-kursen) som ett vanligt program med ikon
#  i Start-menyn och på skrivbordet.
#
#  Du behöver inte köra den här filen direkt. Dubbelklicka i stället på:
#    installera.cmd      installerar Kursappen (eller installerar om)
#    avinstallera.cmd    tar bort Kursappen
#
#  Kursappen körs med Python direkt från repomappen, så när läraren
#  uppdaterar den (git pull) startar den om av sig själv. Python behöver
#  inte vara installerat: kursens egen Python hämtas till
#  %LOCALAPPDATA%\KursappenDocker\python första gången.
# =========================================================================
param([switch]$Avinstallera)

# Continue: felen från docker och python kontrolleras med $LASTEXITCODE i stället
$ErrorActionPreference = 'Continue'
$repo = Split-Path $PSScriptRoot -Parent
$app = Join-Path $repo 'verktyg\kursappen\app.py'
$namn = 'Kursappen Docker'
$genvagar = @(
    (Join-Path ([Environment]::GetFolderPath('Programs')) "$namn.lnk"),
    (Join-Path ([Environment]::GetFolderPath('Desktop')) "$namn.lnk")
)
# Startar med Windows (utan att öppna webbläsaren), så att arbetet pushas av sig själv
$autostart = Join-Path ([Environment]::GetFolderPath('Startup')) "$namn.lnk"

function Stoppa-App {
    try {
        Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:5283/api/stang' -TimeoutSec 3 | Out-Null
        Write-Host "Stänger $namn som är igång ..."
        Start-Sleep -Seconds 1
    } catch {
        # inte igång
    }
}

Write-Host ""
if ($Avinstallera) {
    Stoppa-App
    ($genvagar + $autostart) | Where-Object { Test-Path $_ } | Remove-Item
    $pyMapp = Join-Path $env:LOCALAPPDATA 'KursappenDocker\python'
    $anvandarPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($anvandarPath) {
        [Environment]::SetEnvironmentVariable('Path', (($anvandarPath -split ';') | Where-Object { $_ -and $_ -ne $pyMapp }) -join ';', 'User')
    }
    if (Test-Path $pyMapp) { Remove-Item $pyMapp -Recurse -Force }
    $valFil = Join-Path $env:LOCALAPPDATA 'KursappenDocker\python.txt'
    if (Test-Path $valFil) { Remove-Item $valFil -Force }
    Write-Host "$namn är avinstallerad. Dina filer och commits påverkas inte." -ForegroundColor Green
    exit 0
}

# 1. Python. Finns redan en Python 3.10 eller nyare (t.ex. från winget eller python.org) används den.
#    Annars hämtas kursens egen Python till din profil: ingen installation och inga administratörsrättigheter.
#    Vilken Python som används sparas i python.txt, så att testa.cmd och dashboard.cmd använder samma.
$dataMapp = Join-Path $env:LOCALAPPDATA 'KursappenDocker'
$pyMapp = Join-Path $dataMapp 'python'
$valFil = Join-Path $dataMapp 'python.txt'
$test = "import sys, http.server, json, socket, subprocess, webbrowser; assert sys.version_info >= (3, 10); print(sys.executable)"

function Prova-Python($kommando, $argument) {
    try {
        $ut = & $kommando @argument -c $test 2>$null
        $sokvag = ($ut | Select-Object -Last 1)
        if ($LASTEXITCODE -eq 0 -and $sokvag -and (Test-Path $sokvag.Trim())) { return $sokvag.Trim() }
    } catch { }
    return $null
}

function Hitta-Python {
    # Pythonstartaren "py" och python.exe i PATH (inte Microsoft Store-genvägen, som bara öppnar Store)
    if (Get-Command py -ErrorAction SilentlyContinue) {
        $p = Prova-Python 'py' @('-3')
        if ($p) { return $p }
    }
    foreach ($kandidat in (Get-Command python.exe -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' -and $_.Source -notlike "$pyMapp*" })) {
        $p = Prova-Python $kandidat.Source @()
        if ($p) { return $p }
    }
    # Vanliga installationsmappar, om PATH inte är uppdaterad än (t.ex. direkt efter winget)
    $mappar = @("$env:LOCALAPPDATA\Programs\Python", "$env:ProgramFiles\Python*", "${env:ProgramFiles(x86)}\Python*")
    foreach ($kandidat in (Get-ChildItem -Path $mappar -Filter python.exe -Recurse -Depth 2 -ErrorAction SilentlyContinue | Sort-Object FullName -Descending)) {
        $p = Prova-Python $kandidat.FullName @()
        if ($p) { return $p }
    }
    return $null
}

$python = Hitta-Python
# Ingen Python: installera den med winget (för dig, utan administratörsrättigheter)
if (-not $python -and (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "Installerar Python 3.13 åt dig med winget (tar någon minut, görs en gång) ..."
    winget install -e --id Python.Python.3.13 --scope user --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    $python = Hitta-Python
}
if ($python) {
    Write-Host "Använder Python som redan finns: $python"
} else {
    # Kursens egen Python
    $pyVersion = '3.13.1'
    $egen = Join-Path $pyMapp 'python.exe'
    if (-not (Test-Path $egen)) {
        $arkitektur = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'amd64' }
        $url = "https://www.python.org/ftp/python/$pyVersion/python-$pyVersion-embed-$arkitektur.zip"
        $zip = Join-Path $env:TEMP "python-$pyVersion-embed.zip"
        Write-Host "Hämtar Python $pyVersion (ungefär 10 MB, görs en gång) ..."
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -ErrorAction Stop
            if (Test-Path $pyMapp) { Remove-Item $pyMapp -Recurse -Force }
            New-Item -ItemType Directory -Force -Path $pyMapp | Out-Null
            Expand-Archive $zip -DestinationPath $pyMapp -Force -ErrorAction Stop
            Remove-Item $zip -Force
        } catch {
            Write-Host "Kunde inte hämta Python från python.org: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    if (Test-Path $egen) { $python = Prova-Python $egen @() }
    if (-not $python) {
        Write-Host ""
        Write-Host "Kunde inte sätta upp Python på den här datorn." -ForegroundColor Red
        Write-Host "Räck upp handen och visa den här rutan."
        exit 1
    }
    Write-Host "Använder kursens egen Python: $python"

    # Så att du kan skriva "python" i nya PowerShell-fönster (övning 17-19), eftersom ingen annan Python finns.
    $anvandarPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $anvandarPath) { $anvandarPath = '' }
    if (($anvandarPath -split ';') -notcontains $pyMapp) {
        [Environment]::SetEnvironmentVariable('Path', ($pyMapp + ';' + $anvandarPath).TrimEnd(';'), 'User')
        Write-Host "Kommandot python finns nu i nya PowerShell-fönster."
    }
}
New-Item -ItemType Directory -Force -Path $dataMapp | Out-Null
[IO.File]::WriteAllText($valFil, $python)
$pythonw = Join-Path (Split-Path $python) 'pythonw.exe'
if (-not (Test-Path $pythonw)) { $pythonw = $python }

# 2. Är Docker igång?
docker version --format '{{.Server.Version}}' *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Docker svarar inte. Starta Docker Desktop, vänta tills det är igång och kör installera.cmd igen." -ForegroundColor Red
    exit 1
}

# 3. Bygg miljön som kontrollerna körs i (görs en gång, tar en stund)
Stoppa-App
& $python $app --bygg
if ($LASTEXITCODE -ne 0) {
    Write-Host "Kunde inte bygga kontrollerna. Läs felet ovanför och fråga läraren." -ForegroundColor Red
    exit 1
}

# 4. Genvägar i Start-menyn och på skrivbordet (utan svart fönster)
$skal = New-Object -ComObject WScript.Shell
foreach ($fil in $genvagar) {
    New-Item -ItemType Directory -Force -Path (Split-Path $fil) | Out-Null
    $genvag = $skal.CreateShortcut($fil)
    $genvag.TargetPath = $pythonw
    $genvag.Arguments = "`"$app`""
    $genvag.WorkingDirectory = $repo
    $genvag.Description = 'Kursappen: din progression i Docker-kursen'
    $genvag.Save()
}
$genvag = $skal.CreateShortcut($autostart)
$genvag.TargetPath = $pythonw
$genvag.Arguments = "`"$app`" --inte-oppna"
$genvag.WorkingDirectory = $repo
$genvag.Description = 'Kursappen startar med Windows och pushar ditt arbete av sig själv'
$genvag.Save()

Write-Host ""
Write-Host "Klart! $namn finns nu i Start-menyn och på skrivbordet, och startar med Windows." -ForegroundColor Green
Write-Host "Den sparar och pushar ditt arbete av sig själv, så att läraren ser din progression."
Write-Host "Startar $namn ..."
Start-Process -FilePath $pythonw -ArgumentList "`"$app`"" -WorkingDirectory $repo

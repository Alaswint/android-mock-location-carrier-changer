$ErrorActionPreference = 'Stop'
$downloadUrl = 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip'
$tempRoot = Join-Path $env:TEMP ('yb-platform-tools-' + [Guid]::NewGuid().ToString('N'))
$zipPath = Join-Path $tempRoot 'platform-tools.zip'
$extractPath = Join-Path $tempRoot 'extract'
$installPath = Join-Path $env:LOCALAPPDATA 'EasyMockLocator\platform-tools'
try {
    [void](New-Item -ItemType Directory -Path $extractPath -Force)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $downloadUrl -OutFile $zipPath -UseBasicParsing
    if ((Get-Item -LiteralPath $zipPath).Length -lt 500000) {
        throw 'Downloaded archive is unexpectedly small.'
    }
    Expand-Archive -LiteralPath $zipPath -DestinationPath $extractPath -Force
    $sourcePath = Join-Path $extractPath 'platform-tools'
    $sourceAdb = Join-Path $sourcePath 'adb.exe'
    if (-not (Test-Path -LiteralPath $sourceAdb)) {
        throw 'The Google archive did not contain platform-tools\adb.exe.'
    }
    $null = & $sourceAdb version 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'The downloaded adb.exe did not pass adb version validation.'
    }
    [void](New-Item -ItemType Directory -Path $installPath -Force)
    Copy-Item -Path (Join-Path $sourcePath '*') -Destination $installPath -Recurse -Force
    $installedAdb = Join-Path $installPath 'adb.exe'
    $null = & $installedAdb version 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'The installed adb.exe did not pass adb version validation.'
    }
    Write-Output $installedAdb
    exit 0
}
catch {
    [Console]::Error.WriteLine('ADB setup failed: ' + $_.Exception.Message)
    exit 1
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
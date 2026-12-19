@echo off
setlocal

set "GRADLE_VERSION=9.3.1"
set "EXPECTED_GRADLE_SHA256=b266d5ff6b90eada6dc3b20cb090e3731302e553a27c5d3e4df1f0d76beaff06"
if not defined GRADLE_USER_HOME set "GRADLE_USER_HOME=%USERPROFILE%\.gradle"
set "INSTALL_DIR=%GRADLE_USER_HOME%\manual\gradle-%GRADLE_VERSION%"
set "GRADLE_BIN=%INSTALL_DIR%\bin\gradle.bat"

if not exist "%GRADLE_BIN%" (
  echo Downloading Gradle %GRADLE_VERSION%...
  powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $gradleHome=$env:GRADLE_USER_HOME; $version='9.3.1'; $expected='b266d5ff6b90eada6dc3b20cb090e3731302e553a27c5d3e4df1f0d76beaff06'; $base=Join-Path $gradleHome 'manual'; $install=Join-Path $base ('gradle-'+$version); $temp=Join-Path $env:TEMP ('lughz-gradle-'+[guid]::NewGuid().ToString('N')); $zip=Join-Path $temp 'gradle.zip'; New-Item -ItemType Directory -Force -Path $base,$temp | Out-Null; Invoke-WebRequest -UseBasicParsing -Uri ('https://services.gradle.org/distributions/gradle-'+$version+'-bin.zip') -OutFile $zip; $actual=(Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant(); if ($actual -ne $expected) { throw 'Gradle archive SHA-256 mismatch; refusing to run.' }; Expand-Archive -LiteralPath $zip -DestinationPath $temp -Force; if (Test-Path $install) { Remove-Item -Recurse -Force $install }; Move-Item -LiteralPath (Join-Path $temp ('gradle-'+$version)) -Destination $install; Remove-Item -Recurse -Force $temp"
  if errorlevel 1 exit /b 1
)

call "%GRADLE_BIN%" --version
if errorlevel 1 exit /b %ERRORLEVEL%
call "%GRADLE_BIN%" %*
exit /b %ERRORLEVEL%

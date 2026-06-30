@echo off
REM ══════════════════════════════════════════════════════════════════════
REM  Lyrion - Release APK Builder
REM  Double-click file ini untuk build APK release otomatis
REM ══════════════════════════════════════════════════════════════════════

setlocal enabledelayedexpansion
cd /d "%~dp0"

REM Warna terminal
color 0B

echo.
echo  ╔══════════════════════════════════════════════════════════════════╗
echo  ║           LYRION - Release APK Builder                           ║
echo  ╚══════════════════════════════════════════════════════════════════╝
echo.

REM ── Cek Flutter ─────────────────────────────────────────────────────────
where flutter >nul 2>&1
if errorlevel 1 (
    echo  [X] Flutter tidak ditemukan di PATH!
    echo      Pastikan Flutter sudah terpasang dan ada di Environment Variables.
    echo.
    pause
    exit /b 1
)

REM ── Timestamp untuk nama file ───────────────────────────────────────────
for /f "tokens=2 delims==" %%I in ('wmic os get localdatetime /value') do set datetime=%%I
set TIMESTAMP=%datetime:~0,4%-%datetime:~4,2%-%datetime:~6,2%_%datetime:~8,2%-%datetime:~10,2%

echo  [*] Memulai build release APK...
echo      Timestamp: %TIMESTAMP%
echo.

REM ── Build APK ───────────────────────────────────────────────────────────
echo  [1/3] Building release APK ^(2-4 menit, sabar ya...^)
echo.
call flutter build apk --release
if errorlevel 1 (
    echo.
    echo  [X] Build gagal! Cek error di atas.
    echo.
    pause
    exit /b 1
)

REM ── Cek APK terbentuk ───────────────────────────────────────────────────
set APK_SRC=build\app\outputs\flutter-apk\app-release.apk
if not exist "%APK_SRC%" (
    echo.
    echo  [X] File APK tidak ditemukan di %APK_SRC%
    echo.
    pause
    exit /b 1
)

REM ── Tentukan folder Desktop ─────────────────────────────────────────────
set DESKTOP=%USERPROFILE%\Desktop
if not exist "%DESKTOP%" set DESKTOP=%USERPROFILE%\OneDrive\Desktop
if not exist "%DESKTOP%" (
    echo  [!] Desktop tidak ditemukan, simpan ke folder Documents
    set DESKTOP=%USERPROFILE%\Documents
)

REM ── Salin APK ke Desktop ────────────────────────────────────────────────
echo.
echo  [2/3] Menyalin APK ke Desktop...

REM File utama: Lyrion.apk (selalu yang terbaru)
copy /Y "%APK_SRC%" "%DESKTOP%\Lyrion.apk" >nul
if errorlevel 1 (
    echo  [X] Gagal menyalin APK!
    pause
    exit /b 1
)

REM Backup: Lyrion_<timestamp>.apk (sebagai arsip versi)
copy /Y "%APK_SRC%" "%DESKTOP%\Lyrion_%TIMESTAMP%.apk" >nul

REM ── Cek ukuran APK ──────────────────────────────────────────────────────
echo.
echo  [3/3] Selesai!
echo.
for %%A in ("%DESKTOP%\Lyrion.apk") do set APK_SIZE=%%~zA
set /a APK_MB=%APK_SIZE% / 1024 / 1024

echo  ╔══════════════════════════════════════════════════════════════════╗
echo  ║                         BUILD BERHASIL                           ║
echo  ╚══════════════════════════════════════════════════════════════════╝
echo.
echo   File APK: %DESKTOP%\Lyrion.apk
echo   Backup:   %DESKTOP%\Lyrion_%TIMESTAMP%.apk
echo   Ukuran:   %APK_MB% MB
echo.

REM ── Hitung SHA-256 untuk verifikasi update ──────────────────────────────
REM Salin nilai hash di bawah ke dokumen Firestore app_config/version (field
REM "sha256"). Aplikasi akan menolak APK yang hash-nya tidak cocok.
set APK_SHA=
for /f "skip=1 tokens=* delims=" %%H in ('certutil -hashfile "%DESKTOP%\Lyrion.apk" SHA256 ^| findstr /v ":"') do (
    if not defined APK_SHA set APK_SHA=%%H
)
set APK_SHA=%APK_SHA: =%
echo   SHA-256 (untuk field "sha256" di Firestore app_config/version):
echo   %APK_SHA%
echo.
echo   Siap dibagikan via WhatsApp / Telegram / Drive!
echo.

REM ── Tanya: buka folder Desktop? ─────────────────────────────────────────
set /p OPEN="  Buka folder Desktop sekarang? (y/N): "
if /i "%OPEN%"=="y" (
    explorer "%DESKTOP%"
)

echo.
pause
endlocal

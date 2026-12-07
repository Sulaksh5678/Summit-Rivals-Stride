@echo off
setlocal
cd /d "%~dp0"
where dotnet >nul 2>nul || (echo Install the .NET 10 x64 SDK first: https://dotnet.microsoft.com/download/dotnet/10.0 & exit /b 1)
echo Building native Stride project. NuGet restore requires internet on first build.
dotnet publish SummitRivals.csproj -c Release -r win-x64 --self-contained false -p:StridePlatform=Windows -o Release-Windows > build-log.txt 2>&1
if errorlevel 1 (type build-log.txt & echo BUILD FAILED. See build-log.txt & exit /b 1)
Release-Windows\SummitRivals.exe --validate-assets >> build-log.txt 2>&1
if errorlevel 1 (type build-log.txt & echo Asset validation failed. & exit /b 1)
echo Build and asset validation completed.
exit /b 0

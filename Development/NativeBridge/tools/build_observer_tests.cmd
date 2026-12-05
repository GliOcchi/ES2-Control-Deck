@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
set "ES2_CMAKE=C:\Program Files\Microsoft Visual Studio\18\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
"%ES2_CMAKE%" -S native\observer-tests -B validation\observer-tests-build -G "Visual Studio 18 2026" -A x64
if errorlevel 1 exit /b 1
"%ES2_CMAKE%" --build validation\observer-tests-build --config Release --parallel 2
if errorlevel 1 exit /b 1
"%ES2_CMAKE%" --build validation\observer-tests-build --config Release --target RUN_TESTS

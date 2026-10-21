@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
set "ES2_CMAKE=C:\Program Files\Microsoft Visual Studio\18\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
set "ES2_CTEST=C:\Program Files\Microsoft Visual Studio\18\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe"
set "ES2_NINJA=C:\Program Files\Microsoft Visual Studio\18\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja\ninja.exe"
"%ES2_CMAKE%" -S native\observer-tests -B validation\xp-cmake-contracts-release -G Ninja "-DCMAKE_MAKE_PROGRAM=%ES2_NINJA%" -DCMAKE_BUILD_TYPE=Release -DCMAKE_TRY_COMPILE_CONFIGURATION=Release
if errorlevel 1 exit /b 1
"%ES2_CMAKE%" --build validation\xp-cmake-contracts-release --parallel 2 --verbose
if errorlevel 1 exit /b 1
"%ES2_CTEST%" --test-dir validation\xp-cmake-contracts-release --output-on-failure


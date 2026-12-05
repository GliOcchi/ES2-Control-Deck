@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
if not exist validation\contracts mkdir validation\contracts
cl /nologo /std:c++20 /EHsc /O2 /W4 tests\quote_policy_tests.cpp /Fo:validation\contracts\tests.obj /Fe:validation\contracts\quote_policy_tests.exe
if errorlevel 1 exit /b 1
validation\contracts\quote_policy_tests.exe

@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
if not exist validation\observer-contracts mkdir validation\observer-contracts
cl /nologo /c /O2 /TC /I native\ES2RewardsNative\vendor\minhook\include native\ES2RewardsNative\vendor\minhook\src\buffer.c native\ES2RewardsNative\vendor\minhook\src\hook.c native\ES2RewardsNative\vendor\minhook\src\trampoline.c native\ES2RewardsNative\vendor\minhook\src\hde\hde64.c /Fo:validation\observer-contracts\
if errorlevel 1 exit /b 1
cl /nologo /std:c++latest /EHsc /Od /W4 /I native\ES2RewardsNative\vendor\minhook\include native\observer-tests\observer_contract_tests.cpp /Fo:validation\observer-contracts\contracts.obj /Fe:validation\observer-contracts\observer_contract_tests.exe /link validation\observer-contracts\buffer.obj validation\observer-contracts\hook.obj validation\observer-contracts\trampoline.obj validation\observer-contracts\hde64.obj bcrypt.lib
if errorlevel 1 exit /b 1
validation\observer-contracts\observer_contract_tests.exe

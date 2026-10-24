@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
if not exist validation\xp-contracts mkdir validation\xp-contracts
cl /nologo /c /O2 /TC /I native\ES2RewardsNative\vendor\minhook\include native\ES2RewardsNative\vendor\minhook\src\buffer.c native\ES2RewardsNative\vendor\minhook\src\hook.c native\ES2RewardsNative\vendor\minhook\src\trampoline.c native\ES2RewardsNative\vendor\minhook\src\hde\hde64.c /Fo:validation\xp-contracts\
if errorlevel 1 exit /b 1
ml64 /nologo /c /Fo validation\xp-contracts\policy.obj native\ES2RewardsNative\src\xp_policy.asm
if errorlevel 1 exit /b 1
ml64 /nologo /c /Fo validation\xp-contracts\fixture.obj native\observer-tests\xp_fixture.asm
if errorlevel 1 exit /b 1
cl /nologo /std:c++latest /EHsc /Od /W4 /I native\ES2RewardsNative\vendor\minhook\include native\observer-tests\xp_policy_tests.cpp /Fo:validation\xp-contracts\tests.obj /Fe:validation\xp-contracts\xp_policy_tests.exe /link validation\xp-contracts\buffer.obj validation\xp-contracts\hook.obj validation\xp-contracts\trampoline.obj validation\xp-contracts\hde64.obj validation\xp-contracts\policy.obj validation\xp-contracts\fixture.obj
if errorlevel 1 exit /b 1
validation\xp-contracts\xp_policy_tests.exe


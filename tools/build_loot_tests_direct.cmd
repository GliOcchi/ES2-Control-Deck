@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
if not exist validation\loot-contracts mkdir validation\loot-contracts
cl /nologo /c /O2 /TC /I native\ES2RewardsNative\vendor\minhook\include native\ES2RewardsNative\vendor\minhook\src\buffer.c native\ES2RewardsNative\vendor\minhook\src\hook.c native\ES2RewardsNative\vendor\minhook\src\trampoline.c native\ES2RewardsNative\vendor\minhook\src\hde\hde64.c /Fo:validation\loot-contracts\
if errorlevel 1 exit /b 1
ml64 /nologo /c /Fo validation\loot-contracts\xp.obj native\ES2RewardsNative\src\xp_policy.asm
if errorlevel 1 exit /b 1
cl /nologo /std:c++latest /EHsc /Od /W4 /I native\ES2RewardsNative\vendor\minhook\include native\observer-tests\loot_policy_tests.cpp /Fo:validation\loot-contracts\tests.obj /Fe:validation\loot-contracts\loot_policy_tests.exe /link validation\loot-contracts\buffer.obj validation\loot-contracts\hook.obj validation\loot-contracts\trampoline.obj validation\loot-contracts\hde64.obj validation\loot-contracts\xp.obj bcrypt.lib
if errorlevel 1 exit /b 1
validation\loot-contracts\loot_policy_tests.exe


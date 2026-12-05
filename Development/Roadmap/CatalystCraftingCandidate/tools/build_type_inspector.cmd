@echo off
call "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat" >nul
if errorlevel 1 exit /b 1
cl /nologo /std:c++17 /EHsc /W4 /I"C:\Program Files\Microsoft Visual Studio\18\Community\DIA SDK\include" validation\type_inspector\pdb_type_inspect.cpp /Fe:validation\type_inspector\pdb_type_inspect.exe /Fo:validation\type_inspector\pdb_type_inspect.obj /link ole32.lib oleaut32.lib

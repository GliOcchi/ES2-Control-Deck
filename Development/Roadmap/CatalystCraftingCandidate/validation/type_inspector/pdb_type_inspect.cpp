// Offline DIA/PDB query tool. Never attaches to a game process or writes game files.
#include <windows.h>
#include <dia2.h>
#include <iostream>
#include <iomanip>

template<class T> struct ComPtr {
    T* p = nullptr;
    ~ComPtr() { if (p) p->Release(); }
    T** out() { return &p; }
    T* operator->() const { return p; }
};

int wmain(int argc, wchar_t** argv) {
    if (argc < 4) {
        std::wcerr << L"Usage: pdb_rewards_inspect DIA_DLL GAME_EXE NAME_PATTERN...\n";
        return 2;
    }
    HRESULT hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (FAILED(hr)) return 3;
    HMODULE module = LoadLibraryW(argv[1]);
    if (!module) { std::wcerr << L"DIA DLL unavailable\n"; return 4; }
    auto get_class = reinterpret_cast<HRESULT(WINAPI*)(REFCLSID, REFIID, LPVOID*)>(
        GetProcAddress(module, "DllGetClassObject"));
    if (!get_class) return 5;
    ComPtr<IClassFactory> factory;
    hr = get_class(__uuidof(DiaSource), IID_IClassFactory, reinterpret_cast<void**>(factory.out()));
    if (FAILED(hr)) return 6;
    ComPtr<IDiaDataSource> source;
    hr = factory->CreateInstance(nullptr, __uuidof(IDiaDataSource), reinterpret_cast<void**>(source.out()));
    if (FAILED(hr)) return 7;
    // DIA locates the adjacent PDB and validates it against the executable's debug record.
    hr = source->loadDataForExe(argv[2], nullptr, nullptr);
    if (FAILED(hr)) { std::wcerr << L"Matching PDB load failed: " << std::hex << hr << L"\n"; return 8; }
    ComPtr<IDiaSession> session;
    if (FAILED(source->openSession(session.out()))) return 9;
    ComPtr<IDiaSymbol> global;
    if (FAILED(session->get_globalScope(global.out()))) return 10;
    std::wcout << L"# DIA loaded a matching PDB for the supplied executable\n";
    std::wcout << L"# pattern\trva\tlength\tname\n";
    for (int i = 3; i < argc; ++i) {

        if (wcsncmp(argv[i], L"data:", 5) == 0) {
            ComPtr<IDiaEnumSymbols> values;
            if (FAILED(session->findChildren(global.p, SymTagData, argv[i]+5,
                    nsfRegularExpression | nsfCaseInsensitive, values.out())) || !values.p) continue;
            ULONG got=0;IDiaSymbol* raw=nullptr;
            while (values->Next(1,&raw,&got)==S_OK && got==1) {
                ComPtr<IDiaSymbol> value;value.p=raw;
                DWORD rva=0;BSTR name=nullptr;
                value->get_relativeVirtualAddress(&rva);value->get_name(&name);
                std::wcout << L"DATA\t0x" << std::hex << rva << L"\t" << (name?name:L"?") << L"\n";
                SysFreeString(name);
            }
            continue;
        }
        if (wcsncmp(argv[i], L"udt:", 4) == 0) {
            ComPtr<IDiaEnumSymbols> types;
            if (FAILED(session->findChildren(global.p, SymTagUDT, argv[i]+4,
                    nsfRegularExpression | nsfCaseInsensitive, types.out())) || !types.p) continue;
            ULONG got=0; IDiaSymbol* raw_type=nullptr;
            while (types->Next(1,&raw_type,&got)==S_OK && got==1) {
                ComPtr<IDiaSymbol> type;type.p=raw_type;
                BSTR tn=nullptr; ULONGLONG bytes=0;
                type->get_name(&tn);type->get_length(&bytes);
                std::wcout << L"TYPE\t" << (tn?tn:L"?") << L"\t0x" << std::hex << bytes << L"\n";
                SysFreeString(tn);
                ComPtr<IDiaEnumSymbols> fields;
                if (FAILED(type->findChildren(SymTagData,nullptr,nsNone,fields.out())) || !fields.p) continue;
                IDiaSymbol* raw_field=nullptr;
                while (fields->Next(1,&raw_field,&got)==S_OK && got==1) {
                    ComPtr<IDiaSymbol> field;field.p=raw_field;
                    DWORD kind=0;field->get_dataKind(&kind);
                    if (kind!=DataIsMember) continue;
                    LONG offset=0;BSTR name=nullptr;BSTR ft=nullptr;ULONGLONG len=0;
                    field->get_offset(&offset);field->get_name(&name);
                    ComPtr<IDiaSymbol> value_type;
                    if (SUCCEEDED(field->get_type(value_type.out())) && value_type.p) {
                        value_type->get_name(&ft);value_type->get_length(&len);
                    }
                    std::wcout << L"MEMBER\t0x" << std::hex << offset << L"\t0x" << len
                               << L"\t" << (name?name:L"?") << L"\t" << (ft?ft:L"<base>") << L"\n";
                    SysFreeString(name);SysFreeString(ft);
                }
            }
            continue;
        }
        if (argv[i][0] == L'@') {
            const auto query_rva = wcstoul(argv[i] + 1, nullptr, 0);
            ComPtr<IDiaSymbol> symbol;
            if (SUCCEEDED(session->findSymbolByRVA(query_rva, SymTagFunction, symbol.out())) && symbol.p) {
                DWORD rva = 0; ULONGLONG length = 0; BSTR name = nullptr;
                symbol->get_relativeVirtualAddress(&rva);
                symbol->get_length(&length);
                symbol->get_name(&name);
                std::wcout << argv[i] << L"\t0x" << std::hex << rva << L"\t0x" << length
                           << L"\t" << (name ? name : L"<unnamed>") << L"\n";
                SysFreeString(name);
            }
            continue;
        }
        ComPtr<IDiaEnumSymbols> symbols;
        hr = session->findChildren(global.p, SymTagFunction, argv[i], nsfRegularExpression | nsfCaseInsensitive, symbols.out());
        if (FAILED(hr) || !symbols.p) continue;
        ULONG fetched = 0;
        IDiaSymbol* raw = nullptr;
        while (symbols->Next(1, &raw, &fetched) == S_OK && fetched == 1) {
            ComPtr<IDiaSymbol> symbol; symbol.p = raw;
            DWORD rva = 0; ULONGLONG length = 0; BSTR name = nullptr;
            symbol->get_relativeVirtualAddress(&rva);
            symbol->get_length(&length);
            symbol->get_name(&name);
            std::wcout << argv[i] << L"\t0x" << std::hex << rva << L"\t0x" << length
                       << L"\t" << (name ? name : L"<unnamed>") << L"\n";
            SysFreeString(name);
        }
    }
    // Keep the DIA module loaded until COM objects are released by their destructors.
    return 0;
}

"""Derive a separate offline UDT member inspector; retain original PDB tool."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
src=(ROOT.parents[1]/'NativeBridge/tools/pdb_rewards_inspect.cpp').read_text(encoding='utf-8')
needle='        if (argv[i][0] == L\'@\') {'
assert src.count(needle)==1
extra=r'''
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
'''
p=ROOT/'validation/type_inspector';p.mkdir(parents=True,exist_ok=True)
(p/'pdb_type_inspect.cpp').write_text(src.replace(needle,extra+needle),encoding='utf-8')

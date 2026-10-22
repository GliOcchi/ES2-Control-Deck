#define NOMINMAX
#include "cost_reader.hpp"
#include "quote_policy.hpp"
#include "read_diagnostics.hpp"
#include <windows.h>
#include <bcrypt.h>
#include <Unreal/CoreUObject/UObject/UnrealType.hpp>
#include <Unreal/NameTypes.hpp>
#include <Helpers/String.hpp>
#include <array>
#include <atomic>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <format>
#include <optional>
#include <type_traits>

namespace es2::catalyst_costs {
namespace {
namespace U=RC::Unreal;
constexpr std::uintptr_t singleton_rva=0x152064c;
constexpr std::uintptr_t thread_id_rva=0x99432b4;
constexpr char expected_sha[]="a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815";
constexpr std::array<unsigned char,32> expected_entry={
 0x48,0x83,0xec,0x28,0x65,0x48,0x8b,0x04,0x25,0x58,0x00,0x00,0x00,0xb9,0x04,0x01,
 0x00,0x00,0x48,0x8b,0x00,0x8b,0x04,0x01,0x39,0x05,0xde,0x88,0x70,0x08,0x0f,0x8f};
std::atomic<bool> initialized{false};
std::uintptr_t module{};
struct RawRow { std::array<unsigned char,8> name{};std::int32_t amount{}; };
struct Snapshot : ReadDiagnostic { std::uint32_t count{};std::array<RawRow,128> rows{}; };
static_assert(sizeof(U::FName)==8 && std::is_trivially_copyable_v<U::FName>);
static_assert(sizeof(U::FScriptMap)==0x50);

template<class T> bool copy(const void* base,std::uintptr_t offset,T& value) noexcept {
    const auto address=reinterpret_cast<std::uintptr_t>(base);
    if (!address || address>UINTPTR_MAX-offset) return false;
    SIZE_T n{};
    return ReadProcessMemory(GetCurrentProcess(),reinterpret_cast<const void*>(address+offset),
                             &value,sizeof(value),&n) && n==sizeof(value);
}
bool entry_matches() noexcept {
    std::array<unsigned char,32> bytes{};
    return copy(reinterpret_cast<void*>(module),singleton_rva,bytes) && bytes==expected_entry;
}
std::optional<std::string> sha256_file(const std::filesystem::path& path) {
    std::ifstream file(path,std::ios::binary);if(!file)return std::nullopt;
    BCRYPT_ALG_HANDLE algorithm{};BCRYPT_HASH_HANDLE hash{};
    struct Cleanup {
        BCRYPT_ALG_HANDLE& algorithm;BCRYPT_HASH_HANDLE& hash;
        ~Cleanup(){if(hash)BCryptDestroyHash(hash);if(algorithm)BCryptCloseAlgorithmProvider(algorithm,0);}
    } cleanup{algorithm,hash};
    if(BCryptOpenAlgorithmProvider(&algorithm,BCRYPT_SHA256_ALGORITHM,nullptr,0)<0)return std::nullopt;
    DWORD size{},copied{};
    if(BCryptGetProperty(algorithm,BCRYPT_OBJECT_LENGTH,reinterpret_cast<PUCHAR>(&size),sizeof(size),&copied,0)<0)
        return std::nullopt;
    std::vector<unsigned char> state(size);
    if(BCryptCreateHash(algorithm,&hash,state.data(),size,nullptr,0,0)<0)return std::nullopt;
    std::array<unsigned char,65536> buffer{};
    while(file){file.read(reinterpret_cast<char*>(buffer.data()),buffer.size());
        if(const auto n=file.gcount();n && BCryptHashData(hash,buffer.data(),static_cast<ULONG>(n),0)<0)return std::nullopt;}
    if(!file.eof())return std::nullopt;
    std::array<unsigned char,32> digest{};
    if(BCryptFinishHash(hash,digest.data(),static_cast<ULONG>(digest.size()),0)<0)return std::nullopt;
    std::string result;for(auto v:digest)result+=std::format("{:02x}",v);return result;
}

// This function executes only inside the narrow SEH wrapper below. It creates
// no Unreal objects and uses the pinned SDK's map layout/valid-index operations.
bool gather_impl(std::int32_t rarity,Snapshot& result) {
    result.stage=1;
    using Singleton=U::UObject& (*)();
    auto* data=&reinterpret_cast<Singleton>(module+singleton_rva)();
    if(data->GetClassPrivate()->GetFullName()!=STR("Class /Script/ES2.GameData"))return false;
    result.stage=2;
    U::UObject* templates{};
    if(!copy(data,0x60,templates) || !templates)return false;
    auto* cls=templates->GetClassPrivate();
    if(cls->GetFullName()!=STR("Class /Script/ES2.ItemTemplates"))return false;
    result.stage=3;
    auto* property=cls->FindProperty(U::FName(STR("CraftingData"),U::FNAME_Find));
    if(!property || property->GetClass().GetFName().ToString()!=STR("MapProperty")
       || property->GetOffset_Internal()!=0x118 || property->GetSize()!=0x50)return false;
    auto* map_property=static_cast<U::FMapProperty*>(property);
    result.stage=4;
    auto* key=map_property->GetKeyProp();auto* value=map_property->GetValueProp();
    if(!key || !value || key->GetSize()!=1 || value->GetSize()!=0x238
       || key->GetMinAlignment()!=1 || value->GetMinAlignment()!=8
       || key->GetClass().GetFName().ToString()!=STR("ByteProperty")
       || value->GetClass().GetFName().ToString()!=STR("StructProperty"))return false;
    result.stage=5;
    const auto outer_layout=U::FScriptMap::GetScriptLayout(1,1,0x238,8);
    if(outer_layout.ValueOffset!=8 || outer_layout.SetLayout.Size!=0x248)return false;
    auto* map=reinterpret_cast<U::FScriptMap*>(reinterpret_cast<unsigned char*>(templates)+0x118);
    result.stage=6;
    const auto count=map->Num(),max=map->GetMaxIndex();
    if(count<1 || count>16 || max<count || max>64)return false;
    unsigned char* row=nullptr;std::int32_t visited=0,matches=0;
    for(std::int32_t i=0;i<max;++i){
        if(!map->IsValidIndex(i))continue;
        ++visited;auto* pair=static_cast<unsigned char*>(map->GetData(i,outer_layout));
        if(!pair)return false;
        if(*pair==rarity){row=pair+outer_layout.ValueOffset;++matches;}
    }
    result.stage=7;
    if(visited!=count || matches!=1 || !row || *row!=rarity)return false;
    auto* costs=reinterpret_cast<U::FScriptMap*>(row+0x198);
    result.stage=8;
    const auto cost_layout=U::FScriptMap::GetScriptLayout(8,4,4,4);
    // Matching EXE native Has/RemoveCraftingResources use 0x14 stride and +8 amount.
    if(cost_layout.ValueOffset!=8 || cost_layout.SetLayout.Size!=0x14)return false;
    result.stage=9;
    const auto n=costs->Num(),max_cost=costs->GetMaxIndex();
    result.map_count=n;result.max_index=max_cost;
    if(n<0 || n>128 || max_cost<n || max_cost>256)return false;
    result.count=0;
    for(std::int32_t i=0;i<max_cost;++i){
        if(!costs->IsValidIndex(i))continue;
        result.stage=11;result.index=i;
        if(result.count>=result.rows.size())return false;
        result.stage=12;
        auto* pair=static_cast<unsigned char*>(costs->GetData(i,cost_layout));
        if(!pair)return false;
        auto& out=result.rows[result.count++];
        std::memcpy(out.name.data(),pair,8);
        std::memcpy(&out.amount,pair+cost_layout.ValueOffset,4);
        result.stage=13;result.amount=out.amount;
        if(out.amount<0)return false;
    }
    result.stage=10;
    return result.count==static_cast<std::uint32_t>(n);
}
bool gather(std::int32_t rarity,Snapshot& result) {
    __try {return gather_impl(rarity,result);}
    __except(GetExceptionCode()==EXCEPTION_ACCESS_VIOLATION || GetExceptionCode()==EXCEPTION_IN_PAGE_ERROR
               ?EXCEPTION_EXECUTE_HANDLER:EXCEPTION_CONTINUE_SEARCH){result.stage|=0x80000000u;return false;}
}
bool equal(const Snapshot& a,const Snapshot& b) {
    if(a.count!=b.count)return false;
    for(std::uint32_t i=0;i<a.count;++i)
        if(a.rows[i].name!=b.rows[i].name || a.rows[i].amount!=b.rows[i].amount)return false;
    return true;
}
bool stringify_impl(const RawRow& row,std::string& name) {
    U::FName value{};std::memcpy(&value,row.name.data(),8);
    name=RC::to_string(value.ToString());return true;
}
bool stringify(const RawRow& row,std::string& name) {
    __try{return stringify_impl(row,name);}
    __except(GetExceptionCode()==EXCEPTION_ACCESS_VIOLATION || GetExceptionCode()==EXCEPTION_IN_PAGE_ERROR
               ?EXCEPTION_EXECUTE_HANDLER:EXCEPTION_CONTINUE_SEARCH){return false;}
}
}
void initialize() noexcept {
    initialized.store(false);
    try {
        std::array<wchar_t,32768> path{};
        const auto n=GetModuleFileNameW(nullptr,path.data(),static_cast<DWORD>(path.size()));
        if(!n || n>=path.size())return;
        const auto sha=sha256_file(path.data());if(!sha || *sha!=expected_sha)return;
        module=reinterpret_cast<std::uintptr_t>(GetModuleHandleW(nullptr));
        if(!module || !entry_matches())return;
        initialized.store(true);
    }catch(...){initialized.store(false);}
}
bool ready() noexcept {return initialized.load();}
bool read(std::int32_t rarity,std::string& text,std::string& reason) noexcept {
    text.clear();reason="UNAVAILABLE";
    const DWORD last_error=GetLastError();
    struct Restore {DWORD error;~Restore(){SetLastError(error);}} restore{last_error};
    try {
        if(!ready() || !entry_matches())return false;
        if(rarity<1 || rarity>6){reason="INVALID_RARITY";return false;}
        DWORD game_thread{};
        if(!copy(reinterpret_cast<void*>(module),thread_id_rva,game_thread) || !game_thread
           || GetCurrentThreadId()!=game_thread){reason="WRONG_THREAD";return false;}
        Snapshot first{},second{};
        if(!gather(rarity,first) || !gather(rarity,second)){
            const auto& failed=second.stage ? second : first;
            reason=refusal(failed);
            return false;
        }
        if(!equal(first,second)){reason="NATIVE_DATA_CHANGED";return false;}
        // Only the exact, validated AddCatalystData field can certify zero
        // additional materials. This says nothing about catalyst ownership.
        if(first.count==0){reason="OK_EMPTY";return true;}
        std::vector<Row> rows;rows.reserve(first.count);
        for(std::uint32_t i=0;i<first.count;++i){
            std::string name;if(!stringify(first.rows[i],name)){reason="INVALID_NATIVE_NAME";return false;}
            rows.push_back({std::move(name),first.rows[i].amount});
        }
        return encode_native(std::move(rows),text,reason);
    }catch(...){text.clear();reason="QUERY_ERROR";return false;}
}
}

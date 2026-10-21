#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "loot_policy.hpp"
#include "loot_build.hpp"
#include "observed_build.hpp"
#include <windows.h>
#include <MinHook.h>
#include <intrin.h>
#include <xmmintrin.h>
#include <array>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstring>
#include <filesystem>
#include <format>
#include <fstream>
#include <mutex>
#include <optional>
#pragma intrinsic(_ReturnAddress)

namespace es2::loot {
namespace {
using Harmless = bool (*)(const void*,void*);
using Generator = void* (*)(void*,std::uint8_t,void*,std::int32_t,float,float);
using ActorQuery = bool (*)(const void*);
Harmless original_harmless{};
Generator original_generator{};
ActorQuery is_espawn{},is_player{};
std::atomic<bool> available{false},started{false};
std::atomic<std::uint64_t> policy_bits{0x3f800000ull};
std::atomic<observer::LogSink> output{};
std::mutex control;
std::uintptr_t harmless_return{};
std::array<std::uintptr_t,2> generator_returns{};
std::array<void*,2> targets{};
std::array<std::array<unsigned char,32>,2> owned{};
bool enable_attempted{};
std::atomic<unsigned> gate_samples{},roll_samples{},scope_samples{};

struct Boundary {
    DWORD error{GetLastError()};
    unsigned fp{_mm_getcsr()};
    Boundary() noexcept { _mm_setcsr((fp|0x1f80u)&~0x3fu); }
    ~Boundary() { _mm_setcsr(fp); SetLastError(error); }
};
template<class T> std::optional<T> read_at(const void* object,std::uintptr_t offset=0) noexcept {
    if (!object) return {};
    const auto base=reinterpret_cast<std::uintptr_t>(object);
    if (base>UINTPTR_MAX-offset) return {};
    T value{}; SIZE_T copied{};
    if (!ReadProcessMemory(GetCurrentProcess(),reinterpret_cast<const void*>(base+offset),
            &value,sizeof(value),&copied) || copied!=sizeof(value)) return {};
    return value;
}
template<std::size_t N> bool matches(void* address,const std::array<unsigned char,N>& expected) noexcept {
    const auto actual=read_at<std::array<unsigned char,N>>(address);
    return actual && *actual==expected;
}
struct Region { void* address{}; const unsigned char* expected{}; std::size_t size{}; };
std::array<Region,9> regions{};
bool extra_regions_match() noexcept {
    std::array<unsigned char,256> data{};
    for (const auto& r:regions) {
        SIZE_T copied{};
        if (!r.address || !r.expected || !r.size || r.size>data.size() ||
            !ReadProcessMemory(GetCurrentProcess(),r.address,data.data(),r.size,&copied) ||
            copied!=r.size || std::memcmp(data.data(),r.expected,r.size)) return false;
    }
    return true;
}
template<std::size_t N> Region region(unsigned char* module,std::uintptr_t rva,
                                      const std::array<unsigned char,N>& bytes) noexcept {
    return {module+rva,bytes.data(),bytes.size()};
}
void say(const std::wstring& line) noexcept {
    try { if(auto sink=output.load()) {
        const auto message=std::format(L"[ES2RewardsLoot/v0.5.0] {}",line);
        sink(message.c_str());
    } } catch (...) {}
}

struct Frame { std::uint64_t bits{}; std::uintptr_t component{},owner{}; bool npc{}; };
thread_local std::array<Frame,16> frames{};
thread_local std::uint64_t depth{};
// Native helpers are pure class/player queries, validated against the exact EXE.
// No C++ object with a destructor may be declared inside this SEH boundary.
__declspec(noinline) bool actor_is_npc(const void* owner) noexcept {
    __try { return owner && is_espawn && is_player && is_espawn(owner) && !is_player(owner); }
    __except((GetExceptionCode()==EXCEPTION_ACCESS_VIOLATION || GetExceptionCode()==EXCEPTION_IN_PAGE_ERROR)
            ? EXCEPTION_EXECUTE_HANDLER : EXCEPTION_CONTINUE_SEARCH) { return false; }
}
std::uint64_t enter(void* component) noexcept {
    Boundary saved;
    const auto token=++depth;
    if (depth>frames.size()) return token; // Overflow scopes are OFF until balanced.
    auto& f=frames[depth-1]; f={};
    if (!available.load()) return token;
    f.bits=policy_bits.load(); // One coherent snapshot for this complete generation.
    if (!(f.bits>>32)) return token;
    f.component=reinterpret_cast<std::uintptr_t>(component);
    const auto owner=read_at<std::uintptr_t>(component,observer::build::owner);
    if (!owner || !*owner) return token;
    f.owner=*owner;
    f.npc=actor_is_npc(reinterpret_cast<void*>(f.owner));
    if (f.npc && scope_samples.fetch_add(1)<16) {
        try { say(std::format(L"INIT owner=0x{:x} remove_penalty={} multiply={} multiplier={}",
            f.owner,bool(f.bits&(1ull<<32)),bool(f.bits&(1ull<<33)),
            std::bit_cast<float>(std::uint32_t(f.bits)))); } catch (...) {}
    }
    return token;
}
void leave(std::uint64_t token) noexcept {
    if (depth && token==depth) {
        if (depth<=frames.size()) frames[depth-1]={};
        --depth;
    } else { depth=0; frames={}; } // Broken scope ownership refuses further attribution.
}
const observer::InitScopeCallbacks callbacks{&enter,&leave};
const Frame* current() noexcept {
    if (!available.load() || !depth || depth>frames.size()) return nullptr;
    const auto& f=frames[depth-1];
    if (!f.npc) return nullptr;
    const auto now=read_at<std::uintptr_t>(reinterpret_cast<void*>(f.component),observer::build::owner);
    return now && *now==f.owner ? &f : nullptr;
}
__declspec(noinline) bool detour_harmless(const void* context,void* owner) {
    const auto caller=reinterpret_cast<std::uintptr_t>(_ReturnAddress());
    const bool result=original_harmless(context,owner); // Exactly once, original args.
    if(caller!=harmless_return) return result; // UI/combat/other callers do no extra state reads.
    Boundary saved;
    const auto* scope=current();
    const bool override=result && scope && caller==harmless_return &&
        reinterpret_cast<std::uintptr_t>(owner)==scope->owner && (scope->bits&(1ull<<32));
    if (override && gate_samples.fetch_add(1)<16) {
        try { say(std::format(L"LEVEL_GATE owner=0x{:x} original=true returned=false",
            scope->owner)); } catch (...) {}
    }
    return override?false:result;
}
bool finite_nonnegative(float value) noexcept {
    const auto bits=std::bit_cast<std::uint32_t>(value);
    return (bits&0x7fffffffu)<0x7f800000u && (!(bits&0x80000000u) || !(bits&0x7fffffffu));
}
__declspec(noinline) void* detour_generator(void* buffer,std::uint8_t type,void* stream,std::int32_t level,float rarity,float quantity) {
    const auto caller=reinterpret_cast<std::uintptr_t>(_ReturnAddress());
    if(caller!=generator_returns[0] && caller!=generator_returns[1])
        return original_generator(buffer,type,stream,level,rarity,quantity);
    float effective=quantity;
    std::uintptr_t owner{};
    bool selected{},applied{};
    {
        Boundary saved;
        const auto* scope=current();
        selected=scope && (caller==generator_returns[0] || caller==generator_returns[1]) &&
            (scope->bits&(1ull<<33));
        if (selected) {
            owner=scope->owner;
            const auto factor=std::bit_cast<float>(std::uint32_t(scope->bits));
            if (finite_nonnegative(quantity)) {
                const float product=quantity*factor;
                // Avoid adding unbounded generation loops to a modded native baseline.
                if (finite_nonnegative(product) && product<=32.f) { effective=product; applied=true; }
            }
        }
    }
    void* result=original_generator(buffer,type,stream,level,rarity,effective);
    if (selected && roll_samples.fetch_add(1)<32) {
        Boundary saved;
        try {
            const auto count=read_at<std::int32_t>(buffer,8);
            const auto count_text=count && *count>=0 && *count<=100000?std::format(L"{}",*count):L"unavailable";
            say(std::format(L"ROLL owner=0x{:x} base_quantity={} effective_quantity={} applied={} item_level={} rarity={} entries={}",
                owner,quantity,effective,applied,level,rarity,count_text));
        } catch (...) {}
    }
    return result; // Preserve the hidden-return-buffer ABI and exact original result.
}
void disable_owned() noexcept {
    for(std::size_t i=0;i<targets.size();++i)
        if(targets[i] && matches(targets[i],owned[i])) MH_DisableHook(targets[i]);
}
bool prepare(const std::array<void*,2>& locations,
             const std::array<std::array<unsigned char,32>,2>& expected) noexcept {
    for(std::size_t i=0;i<locations.size();++i) if(!matches(locations[i],expected[i])) return false;
    std::array<void*,2> detours{reinterpret_cast<void*>(&detour_harmless),reinterpret_cast<void*>(&detour_generator)};
    std::array<void*,2> originals{};
    std::size_t created{};
    for(;created<locations.size();++created)
        if(MH_CreateHook(locations[created],detours[created],&originals[created])!=MH_OK) break;
    auto remove_prepared=[&] { for(std::size_t i=0;i<created;++i) MH_RemoveHook(locations[i]); };
    if(created!=locations.size()) { remove_prepared(); return false; }
    if(!observer::attach_init_scope(&callbacks)) { remove_prepared(); return false; }
    original_harmless=reinterpret_cast<Harmless>(originals[0]);
    original_generator=reinterpret_cast<Generator>(originals[1]);
    for(std::size_t i=0;i<locations.size();++i) {
        if(!matches(locations[i],expected[i]) || MH_QueueEnableHook(locations[i])!=MH_OK) {
            for(std::size_t k=0;k<locations.size();++k) MH_QueueDisableHook(locations[k]);
            observer::detach_init_scope(&callbacks); remove_prepared(); return false;
        }
    }
    targets=locations; enable_attempted=true;
    const auto status=MH_ApplyQueued();
    bool readable=true;
    for(std::size_t i=0;i<targets.size();++i) {
        const auto actual=read_at<std::array<unsigned char,32>>(targets[i]);
        if(actual) owned[i]=*actual; else readable=false;
    }
    if(status!=MH_OK || !readable) {
        observer::detach_init_scope(&callbacks); disable_owned(); return false;
    }
    available.store(true);
    return true;
}
}

Settings settings() noexcept {
    const auto bits=policy_bits.load();
    return {available.load(),bool(bits&(1ull<<32)),bool(bits&(1ull<<33)),std::bit_cast<float>(std::uint32_t(bits))};
}
bool configure(bool remove_penalty,bool multiply,double factor) noexcept {
    Boundary saved;
    std::lock_guard lock(control);
    if(!std::isfinite(factor) || factor<0 || factor>10) return false;
    if(remove_penalty || multiply) {
        if(!available.load()) return false;
        if(!extra_regions_match() || !matches(targets[0],owned[0]) || !matches(targets[1],owned[1])) {
            policy_bits.store(0x3f800000ull); available.store(false);
            observer::detach_init_scope(&callbacks);
            say(L"UNAVAILABLE code ownership changed; options OFF; restart required"); return false;
        }
    }
    policy_bits.store(std::uint64_t(std::bit_cast<std::uint32_t>(static_cast<float>(factor))) |
        (std::uint64_t(remove_penalty)<<32) | (std::uint64_t(multiply)<<33));
    return true;
}
void start(observer::LogSink sink) noexcept {
    if(started.exchange(true)) return;
    Boundary saved;
    std::lock_guard lock(control);
    output.store(sink);
    try {
        if(!observer::ready()) { say(L"UNAVAILABLE verified observer not active"); return; }
        HMODULE self{}; std::array<wchar_t,32768> path{};
        if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCWSTR>(&start),&self)) return;
        const auto n=GetModuleFileNameW(self,path.data(),static_cast<DWORD>(path.size()));
        if(!n || n>=path.size()) return;
        std::ifstream marker(std::filesystem::path(path.data()).parent_path().parent_path()/L"loot_experiment.enabled");
        std::string first; std::getline(marker,first);
        if(!first.empty() && first.back()=='\r') first.pop_back();
        if(first!="LOOT_POLICY_EXPERIMENT_V1") { say(L"DISABLED opt-in absent"); return; }
        auto* module=reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
        regions={
            region(module,build::is_espawn_rva,build::is_espawn),
            region(module,build::is_player_rva,build::is_player),
            region(module,build::pawn_class_rva,build::pawn_class),
            region(module,build::is_child_rva,build::is_child),
            region(module,build::predicate_call_rva,build::predicate_call),
            region(module,build::ordinary_gate_rva,build::ordinary_gate),
            region(module,build::quantity_call_1_rva,build::quantity_call_1),
            region(module,build::quantity_call_2_rva,build::quantity_call_2),
            region(module,build::owner_load_rva,build::owner_load)
        };
        if(!extra_regions_match()) { say(L"ABORT native helper/caller layout mismatch"); return; }
        is_espawn=reinterpret_cast<ActorQuery>(module+build::is_espawn_rva);
        is_player=reinterpret_cast<ActorQuery>(module+build::is_player_rva);
        harmless_return=reinterpret_cast<std::uintptr_t>(module+build::harmless_return_rva);
        for(std::size_t i=0;i<2;++i) generator_returns[i]=reinterpret_cast<std::uintptr_t>(module+build::generator_returns[i]);
        if(!prepare({module+build::harmless_entry_rva,module+build::generator_entry_rva},
                    {build::harmless_entry,build::generator_entry})) { say(L"ABORT native hook/scope preparation"); return; }
        say(L"READY remove_penalty=false multiply=false multiplier=1; NPC-only, generation-only; V1 unchanged");
    } catch(...) { available.store(false); observer::detach_init_scope(&callbacks); say(L"ABORT initialization exception"); }
}
void stop() noexcept {
    Boundary saved;
    std::lock_guard lock(control);
    policy_bits.store(0x3f800000ull); available.store(false);
    observer::detach_init_scope(&callbacks);
    if(enable_attempted) disable_owned();
    output.store(nullptr);
    // Keep trampolines and callback storage until process exit; observer pins this DLL.
}
}


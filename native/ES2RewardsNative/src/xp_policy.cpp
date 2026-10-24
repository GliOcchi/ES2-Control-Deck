#define NOMINMAX
#include "xp_policy.hpp"
#include "xp_build.hpp"
#include <windows.h>
#include <MinHook.h>
#include <atomic>
#include <bit>
#include <cmath>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <array>
#include <mutex>

extern "C" {
alignas(8) std::atomic<std::uint64_t> es2_xp_policy_bits{0x3f800000ull};
void* es2_xp_scale_original{};
void* es2_xp_scale_continue{};
void es2_xp_scale_detour();
}
static_assert(sizeof(es2_xp_policy_bits)==8 && decltype(es2_xp_policy_bits)::is_always_lock_free);
namespace es2::xp {
namespace {
std::atomic<bool> available{false};
std::mutex control;
observer::LogSink logger{};
void* target{};
std::array<unsigned char,32> owned{};
bool attempted{};

template<std::size_t N> bool matches(void* address, const std::array<unsigned char,N>& expected) noexcept {
    std::array<unsigned char,N> actual{}; SIZE_T copied{};
    return ReadProcessMemory(GetCurrentProcess(),address,actual.data(),N,&copied) && copied==N && actual==expected;
}
void say(const wchar_t* line) noexcept {
    const auto saved=GetLastError();
    if (logger) logger(line);
    SetLastError(saved);
}
bool prepare(void* address, void* continuation) noexcept {
    if (!matches(address,build::entry)) return false;
    void* trampoline{};
    if (MH_CreateHook(address,reinterpret_cast<void*>(&es2_xp_scale_detour),&trampoline)!=MH_OK) return false;
    es2_xp_scale_original=trampoline;
    es2_xp_scale_continue=continuation;
    if (!matches(address,build::entry)) { MH_RemoveHook(address); return false; }
    target=address;
    attempted=true;
    const auto status=MH_EnableHook(address);
    SIZE_T copied{};
    const bool read=ReadProcessMemory(GetCurrentProcess(),address,owned.data(),owned.size(),&copied) && copied==owned.size();
    if (status!=MH_OK || !read) {
        if (read && matches(address,owned)) MH_DisableHook(address);
        return false;
    }
    available.store(true);
    return true;
}
}
Settings settings() noexcept {
    const auto bits=es2_xp_policy_bits.load();
    return {available.load(),bool(bits&(1ull<<32)),bool(bits&(1ull<<33)),std::bit_cast<float>(std::uint32_t(bits))};
}
bool configure(bool remove_penalty,bool multiply,double multiplier) noexcept {
    std::lock_guard lock(control);
    if (!std::isfinite(multiplier) || multiplier<0 || multiplier>100) return false;
    if ((remove_penalty||multiply) && !available.load()) return false;
    const auto value=std::bit_cast<std::uint32_t>(static_cast<float>(multiplier));
    es2_xp_policy_bits.store(std::uint64_t(value)|(std::uint64_t(remove_penalty)<<32)|(std::uint64_t(multiply)<<33));
    return true;
}
void start(observer::LogSink sink) noexcept {
    std::lock_guard lock(control);
    logger=sink;
    try {
        if (!observer::ready()) { say(L"[ES2RewardsXP/v0.4.0] UNAVAILABLE verified observer not active"); return; }
        HMODULE self{}; std::array<wchar_t,32768> path{};
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCWSTR>(&start),&self)) return;
        const auto n=GetModuleFileNameW(self,path.data(),static_cast<DWORD>(path.size()));
        if (!n || n>=path.size()) return;
        std::ifstream marker(std::filesystem::path(path.data()).parent_path().parent_path()/L"xp_experiment.enabled");
        std::string first; std::getline(marker,first);
        if (!first.empty() && first.back()=='\r') first.pop_back();
        if (first!="XP_POLICY_EXPERIMENT_V1") { say(L"[ES2RewardsXP/v0.4.0] DISABLED opt-in absent"); return; }
        auto* module=reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
        if (!matches(module+build::cold_rva,build::cold) || !matches(module+build::gates_rva,build::gates)) {
            say(L"[ES2RewardsXP/v0.4.0] ABORT scaling/eligibility bytes differ"); return;
        }
        if (!prepare(module+build::scale_rva,module+build::continue_rva)) {
            say(L"[ES2RewardsXP/v0.4.0] ABORT scale adapter preparation"); return;
        }
        say(L"[ES2RewardsXP/v0.4.0] READY remove_penalty=false multiply=false multiplier=1; V1 bridge remains unchanged");
    } catch (...) { available.store(false); say(L"[ES2RewardsXP/v0.4.0] ABORT initialization exception"); }
}
void stop() noexcept {
    std::lock_guard lock(control);
    es2_xp_policy_bits.store(0x3f800000ull);
    available.store(false);
    if (attempted && matches(target,owned)) MH_DisableHook(target);
    // Observer pins the DLL; keep trampoline allocated for in-flight callbacks.
    logger=nullptr;
}
}


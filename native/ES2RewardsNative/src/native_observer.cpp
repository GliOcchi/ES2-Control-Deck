#define NOMINMAX
#include "native_observer.hpp"
#include "observed_build.hpp"
#include <windows.h>
#include <bcrypt.h>
#include <MinHook.h>
#include <array>
#include <atomic>
#include <cmath>
#include <xmmintrin.h>
#include <cstring>
#include <filesystem>
#include <format>
#include <fstream>
#include <optional>
#include <string>
#include <vector>

namespace es2::observer {
namespace {
using LootInit = void (*)(void*, std::int32_t, std::int32_t);
using LootDrop = void (*)(void*, bool);
using XpDeath = void (*)(void*, void*, void*, void*);
using XpGrant = bool (*)(float, bool, bool, float);
LootInit original_init{};
LootDrop original_drop{};
XpDeath original_death{};
XpGrant original_grant{};
std::atomic<LogSink> output{};
std::atomic<bool> accepting{false};
std::atomic<bool> started{false};
std::atomic<const InitScopeCallbacks*> init_scope_callbacks{};
std::atomic<std::uint64_t> sequence{0}, init_count{0}, drop_count{0}, death_count{0};
std::array<void*, 4> addresses{};
std::array<std::array<unsigned char, 32>, 4> active_entries{};
bool enable_attempted{};

void say(const std::wstring& message) noexcept {
    try {
        if (auto sink = output.load()) {
            auto line = std::format(L"[ES2RewardsObserver/v0.3.0] {}", message);
            sink(line.c_str());
        }
    } catch (...) { /* Diagnostic failures must not affect game execution. */ }
}

template<class T> std::optional<T> read_at(const void* object, std::uintptr_t offset) noexcept {
    if (!object) return std::nullopt;
    const auto base = reinterpret_cast<std::uintptr_t>(object);
    if (base > UINTPTR_MAX - offset) return std::nullopt;
    T value{}; SIZE_T copied{};
    if (!ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<const void*>(base + offset),
                           &value, sizeof(value), &copied) || copied != sizeof(value)) return std::nullopt;
    return value;
}

template<class T> std::wstring display(std::optional<T> value) {
    return value ? std::format(L"{}", *value) : L"unavailable";
}

std::wstring loot_snapshot(void* component) {
    const auto owner = read_at<std::uintptr_t>(component, build::owner);
    return std::format(L"component=0x{:x} owner=0x{:x} entries={} spawned={} quantity={}",
        reinterpret_cast<std::uintptr_t>(component), owner.value_or(0),
        display(read_at<std::int32_t>(component, build::loot_entries_num)),
        display(read_at<std::int32_t>(component, build::spawned_pickups_num)),
        display(read_at<float>(component, build::loot_quantity)));
}

bool sample(std::atomic<std::uint64_t>& counter, std::uint64_t limit) noexcept {
    return accepting.load() && counter.fetch_add(1) < limit;
}

template<class F> void diagnostic(F&& function) noexcept {
    const DWORD previous_error = GetLastError();
    const auto previous_fp = _mm_getcsr();
    _mm_setcsr((previous_fp | 0x1f80u) & ~0x3fu);
    try { function(); } catch (...) {}
    // Logging and failed memory reads must not change the original call's Win32 TLS state.
    SetLastError(previous_error);
    _mm_setcsr(previous_fp);
}

void detour_init(void* component, std::int32_t level, std::int32_t seed) {
    const auto* callbacks = init_scope_callbacks.load();
    std::uint64_t token{};
    if (callbacks) diagnostic([&] { token = callbacks->enter(component); });
    struct ScopedLeave {
        const InitScopeCallbacks* callbacks;
        std::uint64_t token;
        ~ScopedLeave() { if (callbacks) diagnostic([&] { callbacks->leave(token); }); }
    } leave{callbacks,token};
    const bool capture = sample(init_count, 32);
    const auto id = capture ? sequence.fetch_add(1) + 1 : 0;
    if (capture) diagnostic([&] { say(std::format(L"BEGIN id={} loot.init thread={} level_override={} seed={} {}",
        id, GetCurrentThreadId(), level, seed, loot_snapshot(component))); });
    original_init(component, level, seed); // Exactly one original call, unchanged arguments.
    if (capture) diagnostic([&] { say(std::format(L"END id={} loot.init {}", id, loot_snapshot(component))); });
}

void detour_drop(void* component, bool subsequent) {
    const bool capture = sample(drop_count, 16);
    const auto id = capture ? sequence.fetch_add(1) + 1 : 0;
    if (capture) diagnostic([&] { say(std::format(L"BEGIN id={} loot.drop thread={} subsequent={} {}",
        id, GetCurrentThreadId(), subsequent, loot_snapshot(component))); });
    original_drop(component, subsequent);
    if (capture) diagnostic([&] { say(std::format(L"END id={} loot.drop {}", id, loot_snapshot(component))); });
}

struct XpScope {
    XpScope* previous;
    std::uint64_t id;
    std::uintptr_t owner;
    unsigned grants{};
};
thread_local XpScope* xp_scope{};
struct ScopeGuard {
    XpScope* previous;
    explicit ScopeGuard(XpScope* current) : previous(xp_scope) { xp_scope = current; }
    ~ScopeGuard() { xp_scope = previous; }
};

void detour_death(void* component, void* owner, void* causer, void* instigator) {
    const bool capture = sample(death_count, 16);
    XpScope scope{xp_scope, capture ? sequence.fetch_add(1) + 1 : 0, reinterpret_cast<std::uintptr_t>(owner)};
    ScopeGuard guard{&scope};
    if (capture) diagnostic([&] { say(std::format(L"BEGIN id={} xp.death thread={} component=0x{:x} owner=0x{:x} xp_before={}",
        scope.id, GetCurrentThreadId(), reinterpret_cast<std::uintptr_t>(component), scope.owner,
        display(read_at<float>(component, build::xp)))); });
    original_death(component, owner, causer, instigator);
    if (capture) diagnostic([&] { say(std::format(L"END id={} xp.death xp_after={} native_grants={}", scope.id,
        display(read_at<float>(component, build::xp)), scope.grants)); });
}

struct PlayerSnapshot {
    std::uintptr_t address{};
    std::optional<std::int32_t> level;
    std::optional<float> xp;
};
PlayerSnapshot player_snapshot() noexcept {
    const auto module = reinterpret_cast<void*>(GetModuleHandleW(nullptr));
    const auto instance = read_at<std::uintptr_t>(module, build::game_instance_pointer);
    if (!instance || !*instance) return {};
    const auto player = read_at<std::uintptr_t>(reinterpret_cast<void*>(*instance), build::player_data);
    if (!player || !*player) return {};
    auto* data = reinterpret_cast<void*>(*player);
    return {*player, read_at<std::int32_t>(data, build::player_level), read_at<float>(data, build::player_xp)};
}

bool detour_grant(float xp, bool hide, bool ignore_cap, float delay) {
    auto* scope = xp_scope;
    const bool capture = accepting.load() && scope && scope->id && ++scope->grants <= 4;
    PlayerSnapshot before{};
    if (capture) diagnostic([&] {
        before = player_snapshot();
        say(std::format(L"BEGIN id={} xp.grant thread={} owner=0x{:x} xp={} hide={} ignore_cap={} delay={} player_level={} player_xp={}",
        scope->id, GetCurrentThreadId(), scope->owner, xp, hide, ignore_cap, delay,display(before.level),display(before.xp))); });
    const bool result = original_grant(xp, hide, ignore_cap, delay);
    if (capture) diagnostic([&] {
        const auto after = player_snapshot();
        std::optional<float> delta;
        if (before.address && before.address==after.address && before.xp && after.xp &&
            std::isfinite(*before.xp) && std::isfinite(*after.xp) && std::isfinite(*after.xp-*before.xp))
            delta = *after.xp-*before.xp;
        say(std::format(L"END id={} xp.grant result={} player_level={} player_xp={} player_delta={}",
            scope->id,result,display(after.level),display(after.xp),display(delta))); });
    return result;
}

std::optional<std::string> sha256_file(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) return std::nullopt;
    BCRYPT_ALG_HANDLE algorithm{}; BCRYPT_HASH_HANDLE hash{};
    struct Cleanup {
        BCRYPT_ALG_HANDLE& algorithm; BCRYPT_HASH_HANDLE& hash;
        ~Cleanup() { if (hash) BCryptDestroyHash(hash); if (algorithm) BCryptCloseAlgorithmProvider(algorithm, 0); }
    } cleanup{algorithm, hash};
    if (BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0) < 0) return std::nullopt;
    DWORD size{}, copied{};
    if (BCryptGetProperty(algorithm, BCRYPT_OBJECT_LENGTH, reinterpret_cast<PUCHAR>(&size), sizeof(size), &copied, 0) < 0)
        return std::nullopt;
    std::vector<unsigned char> state(size);
    if (BCryptCreateHash(algorithm, &hash, state.data(), size, nullptr, 0, 0) < 0) return std::nullopt;
    std::array<unsigned char, 65536> buffer{};
    while (file) {
        file.read(reinterpret_cast<char*>(buffer.data()), buffer.size());
        if (const auto count = file.gcount(); count && BCryptHashData(hash, buffer.data(), static_cast<ULONG>(count), 0) < 0)
            return std::nullopt;
    }
    if (!file.eof()) return std::nullopt;
    std::array<unsigned char, 32> digest{};
    if (BCryptFinishHash(hash, digest.data(), static_cast<ULONG>(digest.size()), 0) < 0) return std::nullopt;
    std::string result;
    for (auto value : digest) result += std::format("{:02x}", value);
    return result;
}

bool entry_matches(void* address, const std::array<unsigned char, 32>& expected) noexcept {
    const auto bytes = read_at<std::array<unsigned char, 32>>(address, 0);
    return bytes && *bytes == expected;
}

void disable_owned_hooks() noexcept {
    // Never overwrite a hook layered by another mod after our activation.
    // Retain trampolines and pin this module so in-flight calls remain valid.
    for (std::size_t i = 0; i < addresses.size(); ++i) {
        if (addresses[i] && entry_matches(addresses[i], active_entries[i])) MH_DisableHook(addresses[i]);
    }
}
} // namespace

void start(LogSink sink) noexcept {
    if (started.exchange(true)) return;
    output.store(sink);
    try {
        HMODULE self{};
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCWSTR>(&start), &self)) { say(L"ABORT module unavailable"); return; }
        std::array<wchar_t, 32768> path{};
        const auto length = GetModuleFileNameW(self, path.data(), static_cast<DWORD>(path.size()));
        if (!length || length >= path.size()) { say(L"ABORT module path unavailable"); return; }
        const auto marker = std::filesystem::path(path.data()).parent_path().parent_path() / L"observer.enabled";
        std::ifstream opt_in(marker); std::string value;
        std::getline(opt_in, value);
        if (!value.empty() && value.back() == '\r') value.pop_back();
        if (value != "READ_ONLY_OBSERVER_V1") { say(L"DISABLED observer.enabled opt-in absent; bridge only"); return; }
        const auto exe_length = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
        if (!exe_length || exe_length >= path.size()) { say(L"ABORT executable path unavailable"); return; }
        const auto digest = sha256_file(path.data());
        if (!digest || *digest != build::sha256) { say(L"ABORT unsupported executable SHA256; no detours enabled"); return; }
        auto* module = reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
        const auto dos = read_at<IMAGE_DOS_HEADER>(module, 0);
        if (!dos || dos->e_magic != IMAGE_DOS_SIGNATURE || dos->e_lfanew < 0) { say(L"ABORT PE header"); return; }
        const auto nt = read_at<IMAGE_NT_HEADERS64>(module, dos->e_lfanew);
        if (!nt || nt->Signature != IMAGE_NT_SIGNATURE || nt->FileHeader.Machine != IMAGE_FILE_MACHINE_AMD64 ||
            nt->OptionalHeader.Magic != IMAGE_NT_OPTIONAL_HDR64_MAGIC) { say(L"ABORT unsupported PE image"); return; }
        for (std::size_t i = 0; i < addresses.size(); ++i) {
            const auto& target = build::targets[i];
            if (target.rva + target.entry.size() > nt->OptionalHeader.SizeOfImage) { say(L"ABORT target outside image"); return; }
            addresses[i] = module + target.rva;
            if (!entry_matches(addresses[i], target.entry)) {
                say(std::format(L"ABORT {} entry differs (possible existing native detour); no detours enabled", target.name)); return;
            }
        }
        // A process-lifetime diagnostic cannot safely be hot-unloaded while a native call is active.
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
            reinterpret_cast<LPCWSTR>(&start), &self)) { say(L"ABORT cannot pin observer module"); return; }
        if (MH_Initialize() != MH_OK) { say(L"ABORT MinHook initialization"); return; }
        std::array<void*, 4> detours{reinterpret_cast<void*>(&detour_init), reinterpret_cast<void*>(&detour_drop),
            reinterpret_cast<void*>(&detour_death), reinterpret_cast<void*>(&detour_grant)};
        std::array<void*, 4> originals{};
        std::size_t created = 0;
        for (; created < addresses.size(); ++created) {
            if (MH_CreateHook(addresses[created], detours[created], &originals[created]) != MH_OK) break;
        }
        if (created != addresses.size()) {
            for (std::size_t i = 0; i < created; ++i) MH_RemoveHook(addresses[i]);
            MH_Uninitialize(); say(L"ABORT trampoline preparation; no detours enabled"); return;
        }
        original_init = reinterpret_cast<LootInit>(originals[0]);
        original_drop = reinterpret_cast<LootDrop>(originals[1]);
        original_death = reinterpret_cast<XpDeath>(originals[2]);
        original_grant = reinterpret_cast<XpGrant>(originals[3]);
        // Recheck after preparing trampolines, immediately before the batched activation.
        for (std::size_t i = 0; i < addresses.size(); ++i) {
            if (!entry_matches(addresses[i], build::targets[i].entry) || MH_QueueEnableHook(addresses[i]) != MH_OK) {
                MH_Uninitialize(); say(L"ABORT target changed before activation; no detours enabled"); return;
            }
        }
        enable_attempted = true;
        const auto status = MH_ApplyQueued();
        for (std::size_t i = 0; i < addresses.size(); ++i)
            active_entries[i] = read_at<std::array<unsigned char, 32>>(addresses[i], 0).value_or(std::array<unsigned char, 32>{});
        if (status != MH_OK) {
            disable_owned_hooks(); say(L"ABORT detour activation; observation OFF; restart before retry"); return;
        }
        accepting.store(true);
        say(L"READY native_detours=4/4 read_only=true caps=init:32,drop:16,xp_death:16; reward capabilities OFF");
    } catch (...) { accepting.store(false); say(L"ABORT observer initialization exception"); }
}

bool ready() noexcept { return accepting.load(); }

bool attach_init_scope(const InitScopeCallbacks* callbacks) noexcept {
    if (!callbacks || !callbacks->enter || !callbacks->leave) return false;
    const InitScopeCallbacks* expected{};
    return init_scope_callbacks.compare_exchange_strong(expected,callbacks);
}
void detach_init_scope(const InitScopeCallbacks* callbacks) noexcept {
    if (callbacks) init_scope_callbacks.compare_exchange_strong(callbacks,nullptr);
}

void stop() noexcept {
    accepting.store(false);
    init_scope_callbacks.store(nullptr);
    output.store(nullptr);
    if (enable_attempted) disable_owned_hooks();
    // Do not free trampolines: an original call may still be using one on another thread.
}
} // namespace es2::observer

// Standalone tests: no UE4SS, no game attachment, no game-state writes.
#include "../ES2RewardsNative/src/native_observer.cpp"
#include <algorithm>
#include <iostream>
#include <mutex>
#include <stdexcept>
#include <thread>

namespace es2::observer {
namespace {
std::vector<std::wstring> lines;
std::mutex lines_mutex;
std::atomic<int> init_calls{}, drop_calls{}, death_calls{}, grant_calls{};
int received_level{}, received_seed{};
bool received_subsequent{};
std::array<void*, 4> received_death{};
float received_xp{}, received_delay{};
bool received_hide{}, received_ignore{};
DWORD init_error{}, drop_error{}, death_error{};
DWORD grant_error{};
unsigned init_fp{};
unsigned enter_calls{},leave_calls{};
std::uintptr_t entered_component{};
std::uint64_t leave_token{};
bool throw_init{};
bool nested_grant_tls_ok{};

void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}
template<class T> void fixture_write(void* object, std::size_t offset, T value) {
    std::memcpy(static_cast<unsigned char*>(object) + offset, &value, sizeof(value));
}
void capture(const wchar_t* line) noexcept {
    try { std::lock_guard lock(lines_mutex); lines.emplace_back(line); } catch (...) {}
    SetLastError(0xfeedbeef); // Deliberately hostile logger; observer must preserve native TLS state.
    _mm_setcsr(0x1fa0); // Also disturb FP status/control; do not leak it into native code.
}
std::uint64_t scope_enter(void* component) noexcept {
    ++enter_calls; entered_component=reinterpret_cast<std::uintptr_t>(component);
    SetLastError(0xbad); _mm_setcsr(0x1fa0); return 77;
}
void scope_leave(std::uint64_t token) noexcept {
    ++leave_calls; leave_token=token; SetLastError(0xbad); _mm_setcsr(0x1fa0);
}
bool contains(std::wstring_view fragment) {
    return std::any_of(lines.begin(), lines.end(), [&](const auto& line) { return line.find(fragment) != std::wstring::npos; });
}

__declspec(noinline) void fixture_init(void* object, std::int32_t level, std::int32_t seed) {
    init_error = GetLastError();
    init_fp = _mm_getcsr();
    ++init_calls; received_level = level; received_seed = seed;
    fixture_write<std::int32_t>(object, build::loot_entries_num, 3);
    if (throw_init) throw std::runtime_error("fixture original exception");
    SetLastError(0x9876);
    _mm_setcsr(0x3f80);
}
__declspec(noinline) void fixture_drop(void* object, bool subsequent) {
    drop_error = GetLastError();
    ++drop_calls; received_subsequent = subsequent;
    fixture_write<std::int32_t>(object, build::spawned_pickups_num, 1);
    SetLastError(0x9876);
}
__declspec(noinline) bool fixture_grant(float xp, bool hide, bool ignore, float delay) {
    grant_error = GetLastError();
    ++grant_calls;
    // The foreign thread is joined before the main-thread grant, avoiding fixture data races.
    received_xp = xp; received_hide = hide; received_ignore = ignore; received_delay = delay;
    SetLastError(0x7654);
    return false;
}
__declspec(noinline) void fixture_death(void* object, void* owner, void* causer, void* instigator) {
    death_error = GetLastError();
    ++death_calls;
    received_death = {object, owner, causer, instigator};
    fixture_write<float>(object, build::xp, 25.f); // Simulated vanilla calculation, not observer behavior.
    std::thread other([] { XpGrant volatile grant = &fixture_grant; grant(42.f, false, true, 0.f); });
    other.join();
    XpGrant volatile grant = &fixture_grant;
    SetLastError(0x2468);
    grant(25.f, true, false, .5f);
    nested_grant_tls_ok = grant_error==0x2468 && GetLastError()==0x7654;
    SetLastError(0x9876);
}

void run_contracts() {
    output.store(&capture);
    require(!read_at<float>(reinterpret_cast<void*>(1), 0), "unreadable address must be unavailable");
    std::array<wchar_t, 32768> exe{};
    GetModuleFileNameW(nullptr, exe.data(), static_cast<DWORD>(exe.size()));
    auto digest = sha256_file(exe.data());
    require(digest && *digest != build::sha256, "test executable must fail game build identity");
    const auto marker = std::filesystem::path(exe.data()).parent_path().parent_path() / L"observer.enabled";
    require(!std::filesystem::exists(marker), "test marker path must be unused");
    start(&capture);
    require(contains(L"DISABLED"), "missing opt-in must disable observation");
    started.store(false);
    { std::ofstream file(marker); file << "READ_ONLY_OBSERVER_V1\n"; }
    start(&capture);
    std::filesystem::remove(marker);
    require(contains(L"ABORT unsupported executable SHA256"), "wrong executable must refuse activation");
    require(!enable_attempted && !accepting.load(), "refusal must not enable hooks");
    require(MH_Initialize() == MH_OK, "MinHook init");

    // Prepare (but never enable or execute) trampolines for each actual game entry fingerprint.
    for (const auto& target : build::targets) {
        auto* copy = VirtualAlloc(nullptr, 4096, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
        require(copy != nullptr, "private fixture allocation");
        std::memset(copy, 0xcc, 4096);
        std::memcpy(copy, target.entry.data(), target.entry.size());
        require(entry_matches(copy, target.entry), "entry fingerprint comparison");
        auto mismatch = target.entry; mismatch[0] ^= 1;
        require(!entry_matches(copy, mismatch), "modified entry must be rejected");
        void* trampoline{};
        require(MH_CreateHook(copy, reinterpret_cast<void*>(&fixture_init), &trampoline) == MH_OK,
                "MinHook must support the actual native prologue");
        require(MH_RemoveHook(copy) == MH_OK, "remove unused fixture trampoline");
        VirtualFree(copy, 0, MEM_RELEASE);
    }

    std::array<void*, 4> fixtures{reinterpret_cast<void*>(&fixture_init), reinterpret_cast<void*>(&fixture_drop),
        reinterpret_cast<void*>(&fixture_death), reinterpret_cast<void*>(&fixture_grant)};
    std::array<void*, 4> detours{reinterpret_cast<void*>(&detour_init), reinterpret_cast<void*>(&detour_drop),
        reinterpret_cast<void*>(&detour_death), reinterpret_cast<void*>(&detour_grant)};
    std::array<void*, 4> originals{};
    for (std::size_t i=0; i<fixtures.size(); ++i) {
        require(MH_CreateHook(fixtures[i], detours[i], &originals[i]) == MH_OK, "fixture hook creation");
        require(MH_QueueEnableHook(fixtures[i]) == MH_OK, "fixture hook queue");
    }
    original_init = reinterpret_cast<LootInit>(originals[0]);
    original_drop = reinterpret_cast<LootDrop>(originals[1]);
    original_death = reinterpret_cast<XpDeath>(originals[2]);
    original_grant = reinterpret_cast<XpGrant>(originals[3]);
    require(MH_ApplyQueued() == MH_OK, "fixture batch activation");
    accepting.store(true);
    const InitScopeCallbacks callback_pair{&scope_enter,&scope_leave};
    const InitScopeCallbacks other_pair{&scope_enter,&scope_leave};
    require(!attach_init_scope(nullptr) && attach_init_scope(&callback_pair),"attach one valid scope owner");
    require(!attach_init_scope(&other_pair),"never replace an existing scope owner");
    detach_init_scope(&other_pair);
    require(!attach_init_scope(&other_pair),"foreign detach must not remove owned callbacks");
    std::array<unsigned char, 512> component{};
    fixture_write<std::uintptr_t>(component.data(), build::owner, 0xabc);
    fixture_write<float>(component.data(), build::xp, 100.f);
    fixture_write<float>(component.data(), build::loot_quantity, 1.f);
    auto expected = component;
    fixture_write<std::int32_t>(expected.data(), build::loot_entries_num, 3);
    fixture_write<std::int32_t>(expected.data(), build::spawned_pickups_num, 1);
    fixture_write<float>(expected.data(), build::xp, 25.f);
    LootInit volatile init = &fixture_init;
    LootDrop volatile drop = &fixture_drop;
    XpDeath volatile death = &fixture_death;
    XpGrant volatile grant = &fixture_grant;
    require(!grant(12.f, false, true, 1.25f), "bool return must be forwarded unchanged");
    require(received_xp==12.f && !received_hide && received_ignore && received_delay==1.25f, "float/bool ABI forwarding");
    require(!contains(L"xp.grant"), "unrelated XP must not be labeled enemy XP");
    _mm_setcsr(0x5f80);
    SetLastError(0x1234); init(component.data(), 17, 12345);
    require(init_error==0x1234 && GetLastError()==0x9876, "loot init must preserve original LastError before/after logging");
    require(init_fp==0x5f80 && _mm_getcsr()==0x3f80,"scope callbacks and diagnostics must preserve original FP state");
    require(enter_calls==1 && leave_calls==1 && leave_token==77 && entered_component==reinterpret_cast<std::uintptr_t>(component.data()),"scope covers exactly one original init");
    SetLastError(0x1234); drop(component.data(), true);
    require(drop_error==0x1234 && GetLastError()==0x9876, "loot drop must preserve original LastError before/after logging");
    SetLastError(0x1234); death(component.data(), reinterpret_cast<void*>(0xabc), reinterpret_cast<void*>(0xdef), reinterpret_cast<void*>(0x123));
    require(death_error==0x1234 && GetLastError()==0x9876, "XP death must preserve original LastError before/after logging");
    require(init_calls==1 && drop_calls==1 && death_calls==1 && grant_calls==3, "exactly-once original calls");
    require(received_level==17 && received_seed==12345 && received_subsequent, "loot arguments unchanged");
    require(received_death==std::array<void*,4>{component.data(),reinterpret_cast<void*>(0xabc),reinterpret_cast<void*>(0xdef),reinterpret_cast<void*>(0x123)}, "death arguments unchanged");
    require(component==expected, "observer must not write any fixture gameplay data");
    require(contains(L"xp_before=100") && contains(L"xp_after=25") && contains(L"native_grants=1"), "native XP snapshots and thread-local attribution");
    require(nested_grant_tls_ok, "nested XP grant must preserve original LastError before/after logging");
    require(contains(L"xp.grant result=false"), "native grant result observation");
    require(!contains(L"xp=42"), "foreign-thread XP must not be attributed to this enemy");
    require(xp_scope==nullptr, "scope cleanup after native death");
    for (int i=0; i<80; ++i) init(component.data(), 17, 12345);
    const auto count = std::count_if(lines.begin(), lines.end(), [](const auto& line) {
        return line.find(L"BEGIN")!=std::wstring::npos && line.find(L"loot.init")!=std::wstring::npos;
    });
    require(count==32 && init_calls==81, "sample cap must not suppress original execution");
    require(enter_calls==81 && leave_calls==81,"scope lifetime must not depend on diagnostic caps");
    throw_init=true;
    bool caught=false;
    try { init(component.data(),17,12345); } catch(const std::runtime_error&) { caught=true; }
    throw_init=false;
    require(caught && enter_calls==82 && leave_calls==82,"scope leave must run when the original throws");
    for (std::size_t i=0; i<fixtures.size(); ++i) {
        addresses[i] = fixtures[i];
        active_entries[i] = *read_at<std::array<unsigned char, 32>>(fixtures[i], 0);
    }
    enable_attempted = true;
    const auto before_stop = lines.size();
    stop();
    init(component.data(), 17, 12345);
    require(init_calls==83 && lines.size()==before_stop && enter_calls==82 && leave_calls==82, "stop must disable observation and callbacks without suppressing originals");
    _mm_setcsr(0x1f80);
    require(MH_Uninitialize()==MH_OK, "fixture cleanup after all calls joined");
    std::cout << "PASS: executable/opt-in refusal, prologue conflicts, all four native trampoline layouts, "
                 "real detour forwarding, unchanged state/args/return/LastError, per-thread XP scopes, bounded logging, safe stop\n";
}
} // namespace
} // namespace es2::observer

int main() {
    try { es2::observer::run_contracts(); return 0; }
    catch (const std::exception& error) { std::cerr << "FAIL: " << error.what() << '\n'; return 1; }
}

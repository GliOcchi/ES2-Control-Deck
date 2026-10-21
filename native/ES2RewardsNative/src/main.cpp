// Fail-closed bridge plus opt-in read-only native implementation observation.
#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <DynamicOutput/DynamicOutput.hpp>
#include "native_observer.hpp"

namespace {
using RC::LuaMadeSimple::Lua;
auto bridge_visible(const Lua& lua) -> bool {
    return lua.is_global_function("ES2RewardsBridge_Ping") &&
           lua.is_global_function("ES2RewardsBridge_Status") &&
           lua.is_global_function("ES2RewardsBridge_Capability") &&
           lua.is_global_function("ES2RewardsBridge_Get") &&
           lua.is_global_function("ES2RewardsBridge_Set");
}
auto ping(const Lua& lua) -> int { lua.set_string("es2-rewards-bridge/1"); return 1; }
auto status(const Lua& lua) -> int { lua.set_string("BRIDGE_ONLY:NO_LOOT_OR_XP_HOOKS"); return 1; }
auto capability(const Lua& lua) -> int { lua.set_bool(false); return 1; }
auto get(const Lua& lua) -> int { lua.set_bool(false); return 1; }
auto set(const Lua& lua) -> int {
    lua.set_bool(false);
    lua.set_string("HOOK_NOT_IMPLEMENTED");
    return 2;
}
class ES2RewardsNative final : public RC::CppUserModBase {
public:
    ES2RewardsNative() {
        ModName = STR("ES2RewardsNative");
        ModVersion = STR("0.3.0-observer-dev");
        ModDescription = STR("Fail-closed Lua bridge; no gameplay patches");
        ModAuthors = STR("ES2 Control Deck contributors");
    }
    ~ES2RewardsNative() override { es2::observer::stop(); }
    auto on_unreal_init() -> void override {
        RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] v0.3.0-observer-dev bridge loaded; reward modifications OFF\n"));
        es2::observer::start([](const wchar_t* message) noexcept {
            try { RC::Output::send<RC::LogLevel::Verbose>(STR("{}\n"), message); }
            catch (...) { /* Never propagate diagnostic logging errors into the game. */ }
        });
    }
    auto on_lua_start(RC::StringViewType mod_name,
                      RC::LuaMadeSimple::Lua& lua,
                      RC::LuaMadeSimple::Lua& main_lua,
                      RC::LuaMadeSimple::Lua& async_lua,
                      RC::LuaMadeSimple::Lua* hook_lua) -> void override {
        (void)async_lua; (void)hook_lua;
        const bool selected = mod_name == STR("CheatMenu") || mod_name == STR("ES2RewardsBridgeTest");
        RC::Output::send<RC::LogLevel::Verbose>(
            STR("[ES2RewardsNative] v0.3.0-observer-dev on_lua_start context='{}' selected={}\n"), mod_name, selected);
        if (!selected) return;
        // main_lua is a lua_newthread child of lua; both share the global table.
        // Register once on lua, then check visibility from the main.lua thread.
        lua.register_function("ES2RewardsBridge_Ping", ping);
        lua.register_function("ES2RewardsBridge_Status", status);
        lua.register_function("ES2RewardsBridge_Capability", capability);
        lua.register_function("ES2RewardsBridge_Get", get);
        lua.register_function("ES2RewardsBridge_Set", set);
        RC::Output::send<RC::LogLevel::Verbose>(
            STR("[ES2RewardsNative] v0.3.0-observer-dev bridge registered for {}; globals lua={} main_lua={}\n"),
            mod_name, bridge_visible(lua), bridge_visible(main_lua));
    }
};
} // namespace

extern "C" {
__declspec(dllexport) RC::CppUserModBase* start_mod() { return new ES2RewardsNative(); }
__declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
}

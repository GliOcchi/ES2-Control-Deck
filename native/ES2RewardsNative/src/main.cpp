// ES2RewardsNative v0.1: diagnostic bridge ONLY; no gameplay hooks or memory writes.
#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <DynamicOutput/DynamicOutput.hpp>

namespace {
using RC::LuaMadeSimple::Lua;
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
        ModVersion = STR("0.2.0-dev");
        ModDescription = STR("Fail-closed Lua bridge; no gameplay patches");
        ModAuthors = STR("ES2 Control Deck contributors");
    }
    auto on_unreal_init() -> void override {
        RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] bridge loaded; hooks OFF\n"));
    }
    auto on_lua_start(RC::StringViewType mod_name,
                      RC::LuaMadeSimple::Lua& lua,
                      RC::LuaMadeSimple::Lua& main_lua,
                      RC::LuaMadeSimple::Lua& async_lua,
                      RC::LuaMadeSimple::Lua* hook_lua) -> void override {
        (void)main_lua; (void)async_lua; (void)hook_lua;
        if (mod_name != STR("CheatMenu") && mod_name != STR("ES2RewardsBridgeTest")) return;
        lua.register_function("ES2RewardsBridge_Ping", ping);
        lua.register_function("ES2RewardsBridge_Status", status);
        lua.register_function("ES2RewardsBridge_Capability", capability);
        lua.register_function("ES2RewardsBridge_Get", get);
        lua.register_function("ES2RewardsBridge_Set", set);
        if (mod_name == STR("CheatMenu")) {
            RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] bridge registered for CheatMenu\n"));
        } else {
            RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] bridge registered for ES2RewardsBridgeTest\n"));
        }
    }
};
} // namespace

extern "C" {
__declspec(dllexport) RC::CppUserModBase* start_mod() { return new ES2RewardsNative(); }
__declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
}

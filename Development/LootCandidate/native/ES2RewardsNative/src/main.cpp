// Unchanged V1 bridge, scoped observer, and independent opt-in XP/loot experiments.
#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <DynamicOutput/DynamicOutput.hpp>
#include "native_observer.hpp"
#include "xp_policy.hpp"
#include "loot_policy.hpp"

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
auto xp_get(const Lua& lua) -> int {
    const auto state = es2::xp::settings();
    lua.set_bool(state.ready); lua.set_bool(state.remove_penalty);
    lua.set_bool(state.multiply); lua.set_float(state.multiplier);
    return 4;
}
auto xp_configure(const Lua& lua) -> int {
    if (lua.get_stack_size()!=3 || !lua.is_bool(1) || !lua.is_bool(2) || !lua.is_number(3)) {
        lua.set_bool(false); lua.set_string("INVALID_ARGUMENTS"); return 2;
    }
    // Getters remove their slot. Consume highest index first.
    const double multiplier=lua.get_number(3);
    const bool multiply=lua.get_bool(2), remove_penalty=lua.get_bool(1);
    const bool ok=es2::xp::configure(remove_penalty,multiply,multiplier);
    lua.set_bool(ok); lua.set_string(ok?"OK":"UNAVAILABLE_OR_INVALID");
    if (ok) try { RC::Output::send<RC::LogLevel::Verbose>(
        STR("[ES2RewardsXP/v0.4.0] CONFIG remove_penalty={} multiply={} multiplier={}\n"),remove_penalty,multiply,multiplier); } catch (...) {}
    return 2;
}
auto loot_get(const Lua& lua) -> int {
    const auto state=es2::loot::settings();
    lua.set_bool(state.ready); lua.set_bool(state.remove_penalty);
    lua.set_bool(state.multiply); lua.set_float(state.multiplier);
    return 4;
}
auto loot_configure(const Lua& lua) -> int {
    if(lua.get_stack_size()!=3 || !lua.is_bool(1) || !lua.is_bool(2) || !lua.is_number(3)) {
        lua.set_bool(false); lua.set_string("INVALID_ARGUMENTS"); return 2;
    }
    const double factor=lua.get_number(3);
    const bool multiply=lua.get_bool(2),remove_penalty=lua.get_bool(1);
    const bool ok=es2::loot::configure(remove_penalty,multiply,factor);
    lua.set_bool(ok); lua.set_string(ok?"OK":"UNAVAILABLE_OR_INVALID");
    if(ok) try { RC::Output::send<RC::LogLevel::Verbose>(
        STR("[ES2RewardsLoot/v0.5.0] CONFIG remove_penalty={} multiply={} multiplier={}\n"),remove_penalty,multiply,factor); } catch(...) {}
    return 2;
}
class ES2RewardsNative final : public RC::CppUserModBase {
public:
    ES2RewardsNative() {
        ModName = STR("ES2RewardsNative");
        ModVersion = STR("0.5.0-loot-candidate");
        ModDescription = STR("Isolated NPC loot and XP experiments; all options default OFF");
        ModAuthors = STR("ES2 Control Deck contributors");
    }
    ~ES2RewardsNative() override { es2::loot::stop(); es2::xp::stop(); es2::observer::stop(); }
    auto on_unreal_init() -> void override {
        RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] v0.5.0-loot-candidate loaded; loot and XP options initially OFF\n"));
        es2::observer::start([](const wchar_t* message) noexcept {
            try { RC::Output::send<RC::LogLevel::Verbose>(STR("{}\n"), message); }
            catch (...) { /* Never propagate diagnostic logging errors into the game. */ }
        });
        es2::xp::start([](const wchar_t* message) noexcept {
            try { RC::Output::send<RC::LogLevel::Verbose>(STR("{}\n"), message); } catch (...) {}
        });
        es2::loot::start([](const wchar_t* message) noexcept {
            try { RC::Output::send<RC::LogLevel::Verbose>(STR("{}\n"),message); } catch(...) {}
        });
    }
    auto on_lua_start(RC::StringViewType mod_name,
                      RC::LuaMadeSimple::Lua& lua,
                      RC::LuaMadeSimple::Lua& main_lua,
                      RC::LuaMadeSimple::Lua& async_lua,
                      RC::LuaMadeSimple::Lua* hook_lua) -> void override {
        (void)async_lua; (void)hook_lua;
        if(mod_name == STR("ES2RewardsLootTest")) {
            lua.register_function("ES2RewardsExperiment_LootGet",loot_get);
            lua.register_function("ES2RewardsExperiment_LootConfigure",loot_configure);
            RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] v0.5.0-loot-candidate loot experiment registered for ES2RewardsLootTest\n"));
            return;
        }
        if (mod_name == STR("ES2RewardsXPTest")) {
            lua.register_function("ES2RewardsExperiment_XPGet",xp_get);
            lua.register_function("ES2RewardsExperiment_XPConfigure",xp_configure);
            RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2RewardsNative] v0.5.0-loot-candidate XP experiment registered for ES2RewardsXPTest\n"));
            return;
        }
        const bool selected = mod_name == STR("CheatMenu") || mod_name == STR("ES2RewardsBridgeTest");
        RC::Output::send<RC::LogLevel::Verbose>(
            STR("[ES2RewardsNative] v0.5.0-loot-candidate on_lua_start context='{}' selected={}\n"), mod_name, selected);
        if (!selected) return;
        // main_lua is a lua_newthread child of lua; both share the global table.
        // Register once on lua, then check visibility from the main.lua thread.
        lua.register_function("ES2RewardsBridge_Ping", ping);
        lua.register_function("ES2RewardsBridge_Status", status);
        lua.register_function("ES2RewardsBridge_Capability", capability);
        lua.register_function("ES2RewardsBridge_Get", get);
        lua.register_function("ES2RewardsBridge_Set", set);
        RC::Output::send<RC::LogLevel::Verbose>(
            STR("[ES2RewardsNative] v0.5.0-loot-candidate bridge registered for {}; globals lua={} main_lua={}\n"),
            mod_name, bridge_visible(lua), bridge_visible(main_lua));
    }
};
} // namespace

extern "C" {
__declspec(dllexport) RC::CppUserModBase* start_mod() { return new ES2RewardsNative(); }
__declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
}

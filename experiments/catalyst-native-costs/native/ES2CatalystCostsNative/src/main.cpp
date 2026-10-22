#include <Mod/CppUserModBase.hpp>
#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <DynamicOutput/DynamicOutput.hpp>
#include <cmath>
#include "cost_reader.hpp"

namespace {
using RC::LuaMadeSimple::Lua;
int status(const Lua& lua) {
    lua.set_bool(es2::catalyst_costs::ready());return 1;
}
int read_costs(const Lua& lua) {
    if (lua.get_stack_size()!=1 || !lua.is_number(1)) {
        lua.set_bool(false);lua.set_string("");lua.set_string("INVALID_ARGUMENTS");return 3;
    }
    const double rarity=lua.get_number(1);
    std::string rows,reason;
    bool ok=false;
    if (std::isfinite(rarity) && rarity>=1 && rarity<=6 && std::floor(rarity)==rarity)
        ok=es2::catalyst_costs::read(static_cast<std::int32_t>(rarity),rows,reason);
    else reason="INVALID_RARITY";
    lua.set_bool(ok);lua.set_string(rows);lua.set_string(reason);return 3;
}
class Costs final:public RC::CppUserModBase {
public:
    Costs() {
        ModName=STR("ES2CatalystCostsNative");ModVersion=STR("0.2.0-read-only");
        ModDescription=STR("Exact-build catalyst application material query; no mutations");
        ModAuthors=STR("ES2 Control Deck contributors");
    }
    void on_unreal_init() override {
        es2::catalyst_costs::initialize();
        RC::Output::send<RC::LogLevel::Verbose>(STR("[ES2CatalystCosts/0.2] READY={} read_only=true\n"),es2::catalyst_costs::ready());
    }
    void on_lua_start(RC::StringViewType name,Lua& lua,Lua& main,Lua& async,Lua* hook) override {
        (void)main;(void)async;(void)hook;
        if (name!=STR("CheatMenu")) return;
        lua.register_function("ES2CatalystCosts_Ready",status);
        lua.register_function("ES2CatalystCosts_Read",read_costs);
    }
};
}
extern "C" {
__declspec(dllexport) RC::CppUserModBase* start_mod() {return new Costs();}
__declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) {delete mod;}
}

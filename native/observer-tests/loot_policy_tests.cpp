// Production observer scopes + real native loot detours + true 16-byte struct-return ABI.
// No game process, game function invocation, spawned items or actual inventory writes.
#include "../ES2RewardsNative/src/native_observer.cpp"
#include "../ES2RewardsNative/src/loot_policy.cpp"
#include "../ES2RewardsNative/src/xp_policy.cpp"
#include <algorithm>
#include <iostream>
#include <stdexcept>
#include <thread>
#include <vector>

namespace fixture {
struct Actor { int kind{1}; int level{22}; bool controlled{}; std::array<unsigned char,23> canary{}; };
using Component=std::array<unsigned char,512>;
struct NativeArray { void* data; std::int32_t count,capacity; };
static_assert(sizeof(NativeArray)==16);
struct Record {
    unsigned init{},predicate{},generator{},class_queries{},stream_ticks{};
    unsigned init_fp{},predicate_fp{},generator_fp{};
    DWORD init_error{},predicate_error{},generator_error{};
    std::uintptr_t predicate_caller{},generator_caller{};
    const void* context{}; void* owner{};
    void* stream{}; std::uint8_t type{}; int level{};
    float rarity{},quantity{};
    bool predicate_result{},other_predicate_result{};
    NativeArray result{};
    std::vector<float> quantities;
};
thread_local Record record;
thread_local void (*midpoint)(){};
thread_local bool throw_generator{};
std::mutex log_mutex;
std::vector<std::wstring> logs;
std::array<unsigned char,32> random_stream{};
std::array<unsigned char,64> dummy_items{};
int player_level=22;

void require(bool ok,const char* message) { if(!ok) throw std::runtime_error(message); }
template<class T> void put(Component& c,std::size_t offset,T value) { std::memcpy(c.data()+offset,&value,sizeof(value)); }
void capture(const wchar_t* message) noexcept {
    try { std::lock_guard lock(log_mutex); logs.emplace_back(message); } catch(...) {}
    SetLastError(0xfeedbeef); _mm_setcsr(0x1fa0);
}
bool query_espawn(const void* pointer) {
    ++record.class_queries; SetLastError(0xbad); _mm_setcsr(0x1fa0);
    const auto* actor=static_cast<const Actor*>(pointer);
    if(actor->kind==99) RaiseException(EXCEPTION_ACCESS_VIOLATION,0,0,nullptr);
    return actor->kind!=0;
}
bool query_player(const void* pointer) {
    ++record.class_queries; SetLastError(0xbad); _mm_setcsr(0x1fa0);
    const auto* actor=static_cast<const Actor*>(pointer);
    return actor->kind==2 || actor->controlled;
}
__declspec(noinline) bool native_predicate(const void* context,void* pointer) {
    ++record.predicate;
    record.predicate_caller=reinterpret_cast<std::uintptr_t>(_ReturnAddress());
    record.context=context; record.owner=pointer;
    record.predicate_error=GetLastError(); record.predicate_fp=_mm_getcsr();
    bool value=false;
    if(pointer && pointer!=reinterpret_cast<void*>(1)) {
        const auto* actor=static_cast<const Actor*>(pointer);
        value=actor->kind!=0 && player_level-actor->level>=4;
    }
    SetLastError(0x3456); _mm_setcsr(0x1f80);
    return value;
}
__declspec(noinline) NativeArray native_generator(std::uint8_t type,void* stream,int level,float rarity,float quantity) {
    ++record.generator; ++record.stream_ticks;
    record.generator_caller=reinterpret_cast<std::uintptr_t>(_ReturnAddress());
    record.generator_error=GetLastError(); record.generator_fp=_mm_getcsr();
    record.type=type; record.stream=stream; record.level=level;
    record.rarity=rarity; record.quantity=quantity; record.quantities.push_back(quantity);
    if(throw_generator) throw std::runtime_error("fixture native generator exception");
    const int count=std::isfinite(quantity) && quantity>=0 && quantity<=100?int(quantity*2):0;
    SetLastError(0x6677); _mm_setcsr(0x3f80);
    return {dummy_items.data(),count,count};
}
__declspec(noinline) bool other_predicate(void* owner) {
    auto value=native_predicate(reinterpret_cast<void*>(0x123),owner);
    volatile int fence=1; (void)fence; return value;
}
__declspec(noinline) NativeArray other_generator(int level,float quantity) {
    auto value=native_generator(7,random_stream.data(),level,3.f,quantity);
    volatile int fence=1; (void)fence; return value;
}
__declspec(noinline) void native_init(void* pointer,int level,int seed) {
    ++record.init; record.init_error=GetLastError(); record.init_fp=_mm_getcsr();
    auto& c=*static_cast<Component*>(pointer);
    void* owner{};
    std::memcpy(&owner,c.data()+0xa0,sizeof(owner));
    put(c,0x140,0);
    const bool harmless=native_predicate(reinterpret_cast<void*>(0xbeef),owner);
    record.predicate_result=harmless;
    if(midpoint) midpoint();
    if(seed==4) record.other_predicate_result=other_predicate(owner);
    if(!harmless) {
        float quantity{}; std::memcpy(&quantity,c.data()+0x124,4);
        NativeArray value{};
        if(seed==2) value=native_generator(7,random_stream.data(),level,3.f,quantity);
        else if(seed==3) value=other_generator(level,quantity);
        else value=native_generator(7,random_stream.data(),level,3.f,quantity);
        record.result=value;
        put(c,0x140,value.count);
    }
}
Component make_component(Actor* actor,float quantity=1.f) {
    Component c; c.fill(0xa5);
    put(c,0xa0,reinterpret_cast<std::uintptr_t>(actor));
    put(c,0x124,quantity); put(c,0x140,0); put(c,0x130,0);
    return c;
}
void invoke(Component& c,int seed=1) { es2::observer::detour_init(c.data(),23,seed); }
void clear() { record={}; midpoint=nullptr; throw_generator=false; }
void assert_xp_unchanged() {
    const auto s=es2::xp::settings();
    require(s.ready && s.remove_penalty && s.multiply && s.multiplier==3.f,"loot must not modify independent XP settings");
}
void run() {
    using namespace es2::loot;
    require(!settings().ready && !settings().remove_penalty && !settings().multiply,"loot default OFF");
    require(!configure(true,true,2),"unavailable capability refuses activation");
    start(&capture);
    require(!settings().ready,"unsupported observer refuses production initialization");
    require(MH_Initialize()==MH_OK,"MinHook initialization");
    // Prepare real game prologues only; never enable/execute copied game code.
    for(const auto* bytes:{&es2::loot::build::harmless_entry,&es2::loot::build::generator_entry}) {
        auto* copy=VirtualAlloc(nullptr,4096,MEM_RESERVE|MEM_COMMIT,PAGE_EXECUTE_READWRITE);
        require(copy!=nullptr,"private prologue fixture");
        std::memset(copy,0xcc,4096); std::memcpy(copy,bytes->data(),bytes->size());
        void* original{};
        require(MH_CreateHook(copy,reinterpret_cast<void*>(&native_predicate),&original)==MH_OK,"native prologue trampoline support");
        require(MH_RemoveHook(copy)==MH_OK,"unused prologue cleanup");
        VirtualFree(copy,0,MEM_RELEASE);
    }
    Actor near_actor{},low{1,12},container{0,12},player{2,22},controlled{1,22,true},fault{99,22};
    auto component=make_component(&near_actor);
    // Discover the fixture's exact authorized return sites before installing detours.
    clear(); native_init(component.data(),23,1);
    const auto predicate_site=record.predicate_caller,gen_site_1=record.generator_caller;
    clear(); native_init(component.data(),23,2);
    const auto gen_site_2=record.generator_caller;
    require(predicate_site && gen_site_1 && gen_site_2 && gen_site_1!=gen_site_2,"two distinct native caller sites");
    harmless_return=predicate_site; es2::loot::generator_returns={gen_site_1,gen_site_2};
    is_espawn=&query_espawn; is_player=&query_player;
    es2::observer::original_init=&native_init;
    es2::observer::output.store(&capture);
    es2::observer::accepting.store(true);
    output.store(&capture);
    std::array<std::array<unsigned char,32>,2> expected{
        *read_at<std::array<unsigned char,32>>(reinterpret_cast<void*>(&native_predicate)),
        *read_at<std::array<unsigned char,32>>(reinterpret_cast<void*>(&native_generator))};
    // Runtime guard machinery is the production code; fixture code/data are its trusted build.
    auto guard_actual=expected[0];
    for(auto& r:regions) r={guard_actual.data(),expected[0].data(),expected[0].size()};
    const std::array<void*,2> locations{reinterpret_cast<void*>(&native_predicate),reinterpret_cast<void*>(&native_generator)};
    auto bad=expected; bad[0][0]^=1;
    require(!prepare(locations,bad) && !settings().ready,"modified native entry refuses activation");
    const es2::observer::InitScopeCallbacks foreign_callbacks{
        +[](void*) noexcept ->std::uint64_t { return 0; },+[](std::uint64_t) noexcept {}};
    require(es2::observer::attach_init_scope(&foreign_callbacks),"foreign scope fixture owner");
    require(!prepare(locations,expected) && matches(locations[0],expected[0]) && matches(locations[1],expected[1]),"scope conflict refuses hooks without overwriting code");
    es2::observer::detach_init_scope(&foreign_callbacks);
    require(prepare(locations,expected) && settings().ready,"real predicate/generator detours and observer scope installed");
    es2::xp::available.store(true);
    require(es2::xp::configure(true,true,3),"independent XP fixture state");

    auto test=[&](Actor& actor,bool penalty,bool multiply,float factor,int expected_calls,float expected_quantity,int seed=1) {
        require(configure(penalty,multiply,factor),"valid loot configuration");
        auto c=make_component(&actor);
        const auto before=c; const auto actor_before=actor;
        clear(); _mm_setcsr(0x5f80); SetLastError(0x1122);
        invoke(c,seed);
        require(record.init==1 && record.predicate==1 && int(record.generator)==expected_calls,"exactly-once native lifecycle");
        require(record.init_error==0x1122 && record.init_fp==0x5f80,"class-query scope preserves native entry state");
        require(record.predicate_error==0x1122 && record.predicate_fp==0x5f80,"predicate input state preserved");
        if(expected_calls) {
            require(record.quantity==expected_quantity && record.type==7 && record.stream==random_stream.data() &&
                    record.level==23 && record.rarity==3.f,"only the final quantity argument may change");
            require(record.generator_error==0x3456 && record.generator_fp==0x1f80,"generator input state preserved");
            require(GetLastError()==0x6677 && _mm_getcsr()==0x3f80,"native generator return state preserved");
            require(record.result.data==dummy_items.data() && record.result.count==int(expected_quantity*2),"hidden return buffer/layout preserved");
            require(record.stream_ticks==1,"never replay random generation");
        } else require(GetLastError()==0x3456 && _mm_getcsr()==0x1f80,"no synthetic grant/generation");
        auto after=c; std::memcpy(after.data()+0x140,before.data()+0x140,4);
        require(after==before && std::memcmp(&actor,&actor_before,sizeof(actor))==0,"no component/actor writes beyond the original's output list");
        require(depth==0,"scope ends at the original init return");
        assert_xp_unchanged();
    };
    test(near_actor,false,false,1,1,1);
    require(record.class_queries==0,"OFF performs no extra actor queries");
    test(low,false,false,1,0,0);
    test(low,true,false,1,1,1);
    test(low,false,true,2,0,0);
    test(low,true,true,2,1,2);
    test(near_actor,false,true,2,1,2);
    test(near_actor,true,true,2,1,2,2);
    test(container,true,true,2,1,1);
    test(player,true,true,2,1,1);
    test(controlled,true,true,2,1,1);
    test(fault,true,true,2,1,1);
    test(near_actor,true,true,2,1,1,3); // Other generator return site, even inside a valid scope.
    require(configure(true,true,2),"both options");
    component=make_component(&low); clear(); invoke(component,4);
    require(!record.predicate_result && record.other_predicate_result,"only InitLootDrop's own harmless query is overridden");
    require(record.predicate==2 && record.generator==1,"no duplicate predicate/generation calls");

    auto boundary_case=[&](float q,float factor,float expected_q) {
        configure(true,true,factor); component=make_component(&near_actor,q); clear();
        _mm_setcsr(0x1f80); SetLastError(0x3456); invoke(component);
        require(std::bit_cast<std::uint32_t>(record.quantity)==std::bit_cast<std::uint32_t>(expected_q),"quantity guard/fallback preserves exact value");
    };
    boundary_case(.5f,2,1);
    boundary_case(1,0,0);
    boundary_case(20,2,20); // Effective cap refuses extra amplification, never clamps vanilla down.
    boundary_case(-1,2,-1);
    boundary_case(std::numeric_limits<float>::max(),2,std::numeric_limits<float>::max());
    boundary_case(std::numeric_limits<float>::infinity(),2,std::numeric_limits<float>::infinity());
    boundary_case(std::bit_cast<float>(0x7fc01234u),2,std::bit_cast<float>(0x7fc01234u));
    configure(true,true,2);
    for(double value:{-1.,11.,std::numeric_limits<double>::infinity(),std::numeric_limits<double>::quiet_NaN()})
        require(!configure(true,true,value) && settings().multiplier==2,"invalid options leave previous state unchanged");
    component=make_component(reinterpret_cast<Actor*>(1)); clear(); invoke(component);
    require(record.quantity==1 && depth==0,"unreadable actor query fails closed without changing native forwarding");

    component=make_component(&near_actor); clear();
    std::array<std::uint64_t,17> tokens{};
    for(auto& token:tokens) token=enter(component.data());
    native_init(component.data(),23,1);
    require(record.quantity==1 && depth==17,"over-capacity scopes remain OFF");
    for(auto it=tokens.rbegin();it!=tokens.rend();++it) leave(*it);
    require(depth==0,"overflow scope balance restores normal attribution");

    configure(true,true,2); component=make_component(&low); clear();
    midpoint=+[] { require(es2::loot::configure(false,false,1),"mid-init OFF"); };
    invoke(component);
    require(record.generator==1 && record.quantity==2,"current init keeps its coherent snapshot after toggling");
    midpoint=nullptr; clear(); invoke(component);
    require(record.generator==0 && record.predicate_result,"next init uses OFF state");

    configure(true,true,2); component=make_component(&near_actor); clear();
    auto nested=make_component(&near_actor);
    static Component* nested_pointer{};
    nested_pointer=&nested;
    midpoint=+[] {
        midpoint=nullptr;
        require(es2::loot::configure(true,true,3),"nested setting");
        invoke(*nested_pointer);
    };
    invoke(component);
    require(record.init==2 && record.generator==2 && record.quantities==std::vector<float>{3,2} && depth==0,"nested scopes restore outer ownership and settings");

    configure(true,true,2); clear();
    float foreign_quantity{};
    std::thread other([&] {
        auto c=make_component(&near_actor);
        native_init(c.data(),23,1); // Same native caller site without an observer scope on this thread.
        foreign_quantity=record.quantity;
    });
    other.join();
    require(foreign_quantity==1,"another thread cannot inherit the current thread's loot scope");

    component=make_component(&near_actor); clear();
    static Component* owner_change_component{};
    static Actor* owner_replacement{};
    owner_change_component=&component; owner_replacement=&container;
    midpoint=+[] { put(*owner_change_component,0xa0,reinterpret_cast<std::uintptr_t>(owner_replacement)); };
    invoke(component);
    require(record.quantity==1 && depth==0,"owner replacement during init cancels stale attribution");

    component=make_component(&near_actor); clear(); throw_generator=true;
    bool caught=false;
    try { invoke(component); } catch(const std::runtime_error&) { caught=true; }
    throw_generator=false;
    require(caught && depth==0,"original exceptions propagate and clear the init scope");
    for(int i=0;i<100;++i) { clear(); invoke(component); require(record.quantity==2 && record.generator==1,"diagnostic caps do not disable actual forwarding/modification"); }
    assert_xp_unchanged();

    // Stop while an InitLootDrop call is active: its captured leave callback stays valid.
    clear(); midpoint=+[] { es2::loot::stop(); };
    invoke(component);
    require(depth==0 && record.quantity==1 && !settings().ready,"safe stop detaches new scopes, drains the active scope and restores native results");
    require(!settings().remove_penalty && !settings().multiply,"stop is OFF");
    require(MH_RemoveHook(locations[0])==MH_OK && MH_RemoveHook(locations[1])==MH_OK,"fixture hook cleanup");

    require(prepare(locations,expected) && configure(true,true,2),"new independent integrity scenario");
    guard_actual[0]^=1;
    require(!configure(true,true,3) && !settings().ready && !settings().remove_penalty && !settings().multiply,
        "changed helper/caller bytes revoke capability and turn both options OFF");
    clear(); invoke(component);
    require(record.quantity==1,"revoked capability preserves native behavior");
    stop(); guard_actual[0]^=1;
    require(MH_RemoveHook(locations[0])==MH_OK && MH_RemoveHook(locations[1])==MH_OK,"integrity scenario cleanup");

    require(prepare(locations,expected) && configure(true,true,2),"new entry ownership scenario");
    auto foreign_patch=owned[0]; foreign_patch[31]^=1;
    DWORD previous{};
    require(VirtualProtect(locations[0],32,PAGE_EXECUTE_READWRITE,&previous),"fixture patch protection");
    std::memcpy(locations[0],foreign_patch.data(),foreign_patch.size());
    DWORD ignored{}; VirtualProtect(locations[0],32,previous,&ignored);
    FlushInstructionCache(GetCurrentProcess(),locations[0],32);
    stop();
    require(matches(locations[0],foreign_patch),"stop must never overwrite a later foreign native patch");
    // Restore this test's own bytes only; never execute the deliberately altered fixture.
    VirtualProtect(locations[0],32,PAGE_EXECUTE_READWRITE,&previous);
    std::memcpy(locations[0],owned[0].data(),owned[0].size());
    VirtualProtect(locations[0],32,previous,&ignored);
    FlushInstructionCache(GetCurrentProcess(),locations[0],32);
    MH_DisableHook(locations[0]);
    require(MH_RemoveHook(locations[0])==MH_OK && MH_RemoveHook(locations[1])==MH_OK,"entry ownership scenario cleanup");
    es2::xp::configure(false,false,1); es2::xp::available.store(false);
    es2::observer::accepting.store(false); es2::observer::output.store(nullptr);
    require(MH_Uninitialize()==MH_OK,"all calls finished before fixture trampoline cleanup");
    _mm_setcsr(0x1f80);
    std::cout<<"PASS: true hidden-return ABI, original calls once, NPC/player/container filters, strict native caller and thread scopes, coherent/nested settings, no actor writes, float/error state, limits/fallbacks, independent XP, exceptions and stop\n";
}
}
int main() { try { fixture::run(); return 0; } catch(const std::exception& e) { std::cerr<<"FAIL: "<<e.what()<<"\n"; return 1; } }


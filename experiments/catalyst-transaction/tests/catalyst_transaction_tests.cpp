#include "../src/catalyst_transaction.hpp"
#include <cassert>
#include <functional>
#include <iostream>
#include <stdexcept>
using namespace es2::equipment;
struct Fake final : Backend {
    bool game=true,free_ready=true,craft_ready=true,compatible=true,returned=true;
    bool throw_pre=false,throw_apply=false,throw_verify=false,missing=false;
    int free_calls=0,craft_calls=0,checks=0,verify_calls=0;
    std::function<void()> during_pre, during_apply;
    Verification outcome{true,true,true,true};
    Snapshot state{{1,1},{2,2},{3,3},{4,4},"weapon",10,20,2,0,"original-native-state",true};
    auto on_game_thread() const noexcept -> bool override { return game; }
    auto available(Mode m) const noexcept -> bool override {return m==Mode::free_editor?free_ready:craft_ready;}
    auto inspect(Handle inv,Handle item) -> std::optional<Snapshot> override {
        ++checks; if(missing || inv!=state.inventory || item!=state.item) return {};
        return state;
    }
    auto preflight(Mode,const Snapshot&,std::string_view) -> bool override {
        if(throw_pre) throw std::runtime_error("preflight");
        if(during_pre) during_pre(); return compatible;
    }
    auto apply_free(const Snapshot&,std::string_view id) -> bool override {
        assert(id=="cat_native");
        ++free_calls; if(during_apply) during_apply();
        if(throw_apply) throw std::runtime_error("after side effect"); return returned;
    }
    auto apply_crafting(const Snapshot&,std::string_view id) -> bool override {
        assert(id=="cat_native");
        ++craft_calls; if(during_apply) during_apply();
        if(throw_apply) throw std::runtime_error("after side effect"); return returned;
    }
    auto verify(Mode,const Snapshot&,std::string_view) -> Verification override {
        ++verify_calls; if(throw_verify) throw std::runtime_error("readback"); return outcome;
    }
    auto request(Mode m=Mode::free_editor) -> Request {return {state,"cat_native",m};}
};
int main(){
    for(auto mode:{Mode::free_editor,Mode::normal_crafting}) {
        Fake b;Runner r;auto q=b.request(mode);
        assert(r.execute(q,b)==Result::verified);
        assert(b.free_calls==(mode==Mode::free_editor));
        assert(b.craft_calls==(mode==Mode::normal_crafting));
        assert(r.execute(q,b)==Result::verified && b.free_calls+b.craft_calls==1);
    }
    {Fake b;Runner r;auto q=b.request();b.free_ready=false;
     assert(r.execute(q,b)==Result::rejected && b.craft_calls==0 && b.free_calls==0);}
    {Fake b;Runner r;auto q=b.request(Mode::normal_crafting);b.craft_ready=false;
     assert(r.execute(q,b)==Result::rejected && b.craft_calls==0 && b.free_calls==0);}
    for(int which=0;which<9;++which){
        Fake b;Runner r;auto q=b.request();
        switch(which){case 0:b.game=false;break;case 1:b.compatible=false;break;
        case 2:b.missing=true;break;case 3:b.state.seed++;break;
        case 4:b.state.item.serial++;break;case 5:b.state.state_token="new maps";break;
        case 6:b.throw_pre=true;break;case 7:q.mode=static_cast<Mode>(99);break;
        case 8:q.expected.eligible=false;break;}
        assert(r.execute(q,b)==Result::rejected && b.free_calls+b.craft_calls==0);
    }
    for(int which=0;which<3;++which){
        Fake b;Runner r;auto q=b.request();b.during_pre=[&]{
            if(which==0)b.state.level++;if(which==1)b.game=false;if(which==2)b.free_ready=false;};
        assert(r.execute(q,b)==Result::rejected && b.free_calls+b.craft_calls==0);
    }
    {Fake b;Runner r;auto q=b.request();b.returned=false;
     assert(r.execute(q,b)==Result::verified && b.free_calls==1 && b.verify_calls==1);}
    {Fake b;Runner r;auto q=b.request();
     b.during_pre=[&]{q.mode=Mode::normal_crafting;q.catalyst_id="different";};
     assert(r.execute(q,b)==Result::verified && b.free_calls==1 && b.craft_calls==0);}
    {Fake b;Runner r;auto q=b.request();
     b.during_pre=[&]{q.expected.seed++;b.state.seed++;};
     assert(r.execute(q,b)==Result::rejected && b.free_calls+b.craft_calls==0);}
    for(int which=0;which<6;++which){
        Fake b;Runner r;auto q=b.request();
        if(which==0)b.throw_apply=true;if(which==1)b.throw_verify=true;
        if(which==2)b.outcome.same_source_item=false;if(which==3)b.outcome.exact_catalyst_change=false;
        if(which==4)b.outcome.derived_state_confirmed=false;if(which==5)b.outcome.resources_confirmed=false;
        assert(r.execute(q,b)==Result::ambiguous);
        assert(r.execute(q,b)==Result::ambiguous && b.free_calls==1 && b.craft_calls==0);
        auto next=b.request();b.throw_apply=false;b.throw_verify=false;b.outcome={true,true,true,true};
        assert(r.execute(next,b)==Result::verified); // runner releases its guard on errors
    }
    {Fake b;Runner r;auto q=b.request();auto nested=b.request(Mode::normal_crafting);
     b.during_apply=[&]{assert(r.execute(q,b)==Result::attempted);assert(r.execute(nested,b)==Result::busy);};
     assert(r.execute(q,b)==Result::verified && b.free_calls==1 && b.craft_calls==0);}
    std::cout<<"PASS: explicit free/crafting dispatch, no fallback, stale object serial/state refusal, preflight revalidation, one-shot ambiguity and reentrancy. No live native adapter or gameplay claim.\n";
}

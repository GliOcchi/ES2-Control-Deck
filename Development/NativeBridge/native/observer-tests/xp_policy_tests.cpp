// Runs the production MASM adapter with real MinHook on copied arithmetic only.
#include "../ES2RewardsNative/src/xp_policy.cpp"
#include <iostream>
#include <thread>
#include <stdexcept>
#include <limits>
#include <vector>
#include <xmmintrin.h>
namespace es2::observer { bool ready() noexcept { return false; } }
struct Snapshot {
    std::uint64_t ax,cx,dx,r8,r10,r11,flags_before,flags_after;
    std::array<std::uint32_t,24> xmm;
    std::uint32_t mxcsr_before,mxcsr_after;
};
extern "C" float xp_fixture(void*,void*,void*,void*,Snapshot*);
void require(bool ok,const char* msg) { if(!ok) throw std::runtime_error(msg); }
template<class T,std::size_t N> void put(std::array<unsigned char,N>& a,std::size_t at,T v) { std::memcpy(a.data()+at,&v,sizeof(v)); }
int main() {
    using namespace es2::xp;
    try {
        require(!settings().ready && !settings().remove_penalty && !settings().multiply,"OFF defaults");
        require(!configure(true,false,1),"unsupported process refuses configuration");
        require(configure(false,false,1),"OFF remains accepted without hooks");
        start(nullptr);
        require(!settings().ready,"unsupported observer refuses start");
        require(MH_Initialize()==MH_OK,"MinHook");
        auto* code=static_cast<unsigned char*>(VirtualAlloc(nullptr,4096,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE));
        require(code!=nullptr,"test code allocation");
        // Copy only the 100-byte inline scaling block, followed by RET. No game calls.
        constexpr std::size_t size=build::continue_rva-build::scale_rva;
        std::memcpy(code,build::cold.data()+build::scale_rva-build::cold_rva,size);
        code[size]=0xc3;
        const float factors[]{.25f,.5f,.75f};
        const std::size_t sites[]{0x30,0x42,0x54};
        for(std::size_t i=0;i<3;++i) {
            std::memcpy(code+256+i*4,&factors[i],4);
            const auto displacement=static_cast<std::int32_t>(256+i*4-sites[i]-8);
            std::memcpy(code+sites[i]+4,&displacement,4);
        }
        DWORD previous{};
        require(VirtualProtect(code,4096,PAGE_EXECUTE_READ,&previous),"executable fixture");
        FlushInstructionCache(GetCurrentProcess(),code,4096);
        auto bad=build::entry; bad[0]^=1;
        require(!matches(code,bad),"conflict fingerprint refusal");
        require(prepare(code,code+size),"actual inline entry trampoline and adapter installation");
        std::array<unsigned char,512> component,player;
        std::array<unsigned char,0x1100> owner;
        component.fill(0xa5); player.fill(0xb6); owner.fill(0xc7);
        auto run=[&](int difference,float base,bool check_context) {
            put(component,0xb8,base); put(player,0x128,20); put(owner,0x10b8,20-difference);
            const auto before=component; const auto player_before=player; const auto owner_before=owner;
            Snapshot s{}; SetLastError(0x12345678);
            const auto value=xp_fixture(component.data(),player.data(),owner.data(),code,&s);
            require(GetLastError()==0x12345678,"LastError unchanged");
            auto after=component; std::memcpy(after.data()+0xb8,before.data()+0xb8,4);
            require(after==before && player==player_before && owner==owner_before,"only component XP may change");
            if(check_context) {
                require(s.ax==0x1122334455667788 && s.cx==0x2233445566778899 && s.dx==0x33445566778899aa,
                    "live arithmetic registers preserved");
                require(s.r8==0x445566778899aabb && s.r10==reinterpret_cast<std::uint64_t>(code) &&
                    s.r11==0x5566778899aabbcc,"other volatile registers preserved");
                require(((s.flags_before^s.flags_after)&0x8d5)==0,"arithmetic flags preserved");
                for(auto lane:s.xmm) require(lane==0xffffffffu,"XMM0-5 preserved");
                require(s.mxcsr_before==s.mxcsr_after,"MXCSR control and status preserved");
            }
            return value;
        };
        for(int d=-2;d<=12;++d) {
            const float factor=d<=0?1.f:d==1?.75f:d==2?.5f:d==3?.25f:0.f;
            require(configure(false,false,1) && run(d,100,false)==100*factor,"OFF exact original scaling");
            require(configure(true,false,1) && run(d,100,true)==100,"remove penalty only");
            require(configure(false,true,2) && run(d,100,true)==200*factor,"multiply only preserves penalty");
            require(configure(true,true,2) && run(d,100,true)==200,"both settings");
        }
        require(configure(true,true,.5) && run(8,100,true)==50,"fractional multiplier");
        require(configure(true,true,0) && run(8,100,true)==0,"zero multiplier");
        require(configure(true,true,2),"valid state");
        for(double v:{-1.,101.,std::numeric_limits<double>::infinity(),std::numeric_limits<double>::quiet_NaN()})
            require(!configure(true,true,v) && settings().multiplier==2,"invalid input leaves state intact");
        require(run(0,std::numeric_limits<float>::max(),false)==std::numeric_limits<float>::max(),"overflow falls back to original");
        const auto mxcsr=_mm_getcsr();
        _mm_setcsr((mxcsr | 0x1f80u) & ~0x43fu); // Unmask overflow; clear pending status.
        const auto unmasked=_mm_getcsr();
        const auto fallback=run(0,std::numeric_limits<float>::max(),false);
        const auto restored=_mm_getcsr();
        _mm_setcsr(mxcsr);
        require(fallback==std::numeric_limits<float>::max() && restored==unmasked,"unmasked overflow safely falls back and restores FP state");
        require(run(0,-100,false)==-100,"negative base falls back");
        require(std::isnan(run(0,std::numeric_limits<float>::quiet_NaN(),false)),"NaN base falls back");
        std::atomic<bool> bad_snapshot{false};
        std::thread changes([&] {
            for(int i=0;i<10000;++i) { configure(false,false,1); configure(true,true,2); }
        });
        for(int i=0;i<10000;++i) { const auto v=run(2,100,false); if(v!=50 && v!=200) bad_snapshot.store(true); }
        changes.join();
        require(!bad_snapshot.load(),"atomic option/multiplier snapshot");
        stop();
        require(!settings().ready && !settings().remove_penalty && !settings().multiply,"safe OFF stop");
        require(run(3,100,false)==25,"original restored after stop");
        require(MH_RemoveHook(code)==MH_OK,"remove fixture hook");
        MH_Uninitialize(); VirtualFree(code,0,MEM_RELEASE);
        std::cout<<"PASS: exact inline trampoline, OFF/penalty/multiplier/combined, all level gaps, no actor writes, GPR/XMM/flags/MXCSR/LastError preservation, invalid/unmasked-overflow fallback, concurrent snapshots, stop\n";
        return 0;
    } catch(const std::exception& e) { std::cerr<<"FAIL: "<<e.what()<<"\n"; return 1; }
}


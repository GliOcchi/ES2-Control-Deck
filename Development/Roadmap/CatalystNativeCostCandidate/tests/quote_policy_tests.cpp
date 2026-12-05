#include "../native/ES2CatalystCostsNative/src/quote_policy.hpp"
#include <cassert>
#include <iostream>
#include <limits>
using namespace es2::catalyst_costs;
int main(){
    std::string out="old";
    assert(encode({{"Iron",3},{"copper",2}},out) && out=="copper|2\niron|3\n");
    for(auto bad:std::vector<std::vector<Row>>{
      {},{{"iron",0}},{{"iron",-1}},{{"iron",1},{"IRON",2}},{{"None",1}},
      {{"",1}},{{"a|b",1}},{{"a\nb",1}},{{std::string(129,'a'),1}},{{"a b",1}},
      {{std::string(1,static_cast<char>(255)),1}}}){
        out="old";assert(!encode(bad,out) && out.empty());
    }
    std::vector<Row> many;
    for(int i=0;i<128;++i)many.push_back({"item_"+std::to_string(i),i+1});
    assert(encode(many,out));many.push_back({"another",1});assert(!encode(many,out) && out.empty());
    assert(encode({{"max_int",std::numeric_limits<std::int32_t>::max()}},out));
    assert(out=="max_int|2147483647\n");
    std::cout<<"PASS bounded canonical quote encoding, hostile names/counts, duplicates, empty and overflow limits\n";
}

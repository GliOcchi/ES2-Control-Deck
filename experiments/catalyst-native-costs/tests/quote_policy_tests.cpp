#include "../native/ES2CatalystCostsNative/src/quote_policy.hpp"
#include <cassert>
#include "../native/ES2CatalystCostsNative/src/read_diagnostics.hpp"
#include <iostream>
#include <limits>
using namespace es2::catalyst_costs;
int main(){
    assert(refusal({9,-1,0,-1,0})=="NATIVE_QUERY_UNAVAILABLE_STAGE_9_COUNT_-1_MAX_0_INDEX_-1_AMOUNT_0");
    assert(refusal({13,2,3,1,0})=="NATIVE_QUERY_UNAVAILABLE_STAGE_13_COUNT_2_MAX_3_INDEX_1_AMOUNT_0");
    assert(refusal({13,2,3,1,-8})=="NATIVE_QUERY_UNAVAILABLE_STAGE_13_COUNT_2_MAX_3_INDEX_1_AMOUNT_-8");
    assert(refusal({0x8000000cu,2,3,1,0})=="NATIVE_READ_FAULT_STAGE_12_COUNT_2_MAX_3_INDEX_1_AMOUNT_0");
    std::string out="old";
    assert(encode({{"Iron",3},{"copper",2}},out) && out=="copper|2\niron|3\n");
    for(auto bad:std::vector<std::vector<Row>>{
      {},{{"iron",0}},{{"iron",-1}},{{"iron",1},{"IRON",2}},{{"None",1}},
      {{"",1}},{{"a|b",1}},{{"a\nb",1}},{{std::string(129,'a'),1}},{{"a b",1}},
      {{std::string(1,static_cast<char>(255)),1}}}){
        out="old";assert(!encode(bad,out) && out.empty());
    }
    std::string reason;
    assert(encode_native({{"Iron",0},{"copper",2}},out,reason));
    assert(out=="copper|2\n" && reason=="OK");
    assert(encode_native({{"iron",0},{"copper",0}},out,reason) && out.empty() && reason=="OK_EMPTY");
    for(auto bad:std::vector<std::vector<Row>>{
      {},{{"iron",-1}},{{"iron",0},{"IRON",2}},{{"iron",0},{"IRON",0}},
      {{"None",0}},{{"a|b",0}},{{"a b",0}},{{"",0}},{{std::string(129,'a'),0}}}){
        out="old";reason="OK_EMPTY";
        assert(!encode_native(bad,out,reason) && out.empty() && reason=="INVALID_COST_ROWS");
    }
    std::vector<Row> many;
    for(int i=0;i<128;++i)many.push_back({"item_"+std::to_string(i),i+1});
    assert(encode(many,out));
    assert(encode_native(many,out,reason) && reason=="OK");many.push_back({"another",1});assert(!encode(many,out) && out.empty());
    assert(!encode_native(many,out,reason) && out.empty());
    assert(encode({{"max_int",std::numeric_limits<std::int32_t>::max()}},out));
    assert(out=="max_int|2147483647\n");
    std::cout<<"PASS strict quotes and authoritative native zero normalization: full validation before filtering, mixed/all-zero, hostile zero names, duplicates, negative quantities and bounds\n";
}

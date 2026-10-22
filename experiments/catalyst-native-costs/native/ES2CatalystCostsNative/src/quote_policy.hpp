#pragma once
#include <algorithm>
#include <charconv>
#include <cstdint>
#include <string>
#include <vector>

namespace es2::catalyst_costs {
struct Row { std::string name; std::int32_t amount; };
inline bool encode(std::vector<Row> rows, std::string& text) {
    text.clear();
    if (rows.empty() || rows.size()>128) return false;
    for (auto& row:rows) {
        if (row.name.empty() || row.name.size()>128 || row.amount<=0) return false;
        for (auto& c:row.name) {
            if (c>='A' && c<='Z') c=static_cast<char>(c-'A'+'a');
            if (!((c>='a' && c<='z') || (c>='0' && c<='9') || c=='_')) return false;
        }
        if (row.name=="none") return false;
    }
    std::sort(rows.begin(),rows.end(),[](const auto& a,const auto& b){return a.name<b.name;});
    std::string result;
    for (std::size_t i=0;i<rows.size();++i) {
        if (i && rows[i-1].name==rows[i].name) return false;
        result+=rows[i].name+'|'+std::to_string(rows[i].amount)+'\n';
    }
    text=std::move(result);return true;
}
}

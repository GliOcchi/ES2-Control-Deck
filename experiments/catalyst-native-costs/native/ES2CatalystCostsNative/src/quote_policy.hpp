#pragma once
#include <algorithm>
#include <charconv>
#include <cstdint>
#include <string>
#include <vector>

namespace es2::catalyst_costs {
struct Row { std::string name; std::int32_t amount; };
inline bool canonicalize(std::vector<Row>& rows, bool allow_zero) {
    if (rows.empty() || rows.size()>128) return false;
    for (auto& row:rows) {
        if (row.name.empty() || row.name.size()>128 || row.amount<0 || (!allow_zero && row.amount==0)) return false;
        for (auto& c:row.name) {
            if (c>='A' && c<='Z') c=static_cast<char>(c-'A'+'a');
            if (!((c>='a' && c<='z') || (c>='0' && c<='9') || c=='_')) return false;
        }
        if (row.name=="none") return false;
    }
    std::sort(rows.begin(),rows.end(),[](const auto& a,const auto& b){return a.name<b.name;});
    for (std::size_t i=1;i<rows.size();++i)
        if (rows[i-1].name==rows[i].name) return false;
    return true;
}
inline bool encode(std::vector<Row> rows, std::string& text) {
    text.clear();
    if (!canonicalize(rows,false)) return false;
    std::string result;
    for (std::size_t i=0;i<rows.size();++i) {
        if (i && rows[i-1].name==rows[i].name) return false;
        result+=rows[i].name+'|'+std::to_string(rows[i].amount)+'\n';
    }
    text=std::move(result);return true;
}
// Call only after authoritative native map admission and matching full snapshots.
// Validate every name, duplicate and amount before omitting zero requirements.
inline bool encode_native(std::vector<Row> rows, std::string& text, std::string& reason) {
    text.clear();reason="INVALID_COST_ROWS";
    if (!canonicalize(rows,true)) return false;
    std::string result;
    for (const auto& row:rows)
        if (row.amount>0) result+=row.name+'|'+std::to_string(row.amount)+'\n';
    reason=result.empty()?"OK_EMPTY":"OK";
    text=std::move(result);return true;
}
}

#pragma once
#include <cstdint>
#include <format>
#include <string>

namespace es2::catalyst_costs {
// Owned scalar diagnostics only; no native pointers, names or extra reads.
struct ReadDiagnostic {
    std::uint32_t stage{};
    std::int32_t map_count{}, max_index{}, index{-1}, amount{};
};
inline std::string refusal(const ReadDiagnostic& d) {
    return std::format("NATIVE_{}_STAGE_{}_COUNT_{}_MAX_{}_INDEX_{}_AMOUNT_{}",
        (d.stage&0x80000000u)?"READ_FAULT":"QUERY_UNAVAILABLE",
        d.stage&0x7fffffffu,d.map_count,d.max_index,d.index,d.amount);
}
}

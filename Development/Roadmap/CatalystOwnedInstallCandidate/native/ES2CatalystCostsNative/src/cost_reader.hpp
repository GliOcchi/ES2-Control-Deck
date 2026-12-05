#pragma once
#include <cstdint>
#include <string>
namespace es2::catalyst_costs {
void initialize() noexcept;
bool ready() noexcept;
// Main-thread only, no inventory/item/material writes or hooks.
bool read(std::int32_t rarity,std::string& rows,std::string& reason) noexcept;
}

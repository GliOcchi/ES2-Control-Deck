#pragma once
#include <cstdint>
#include "native_observer.hpp"
namespace es2::xp {
struct Settings { bool ready; bool remove_penalty; bool multiply; float multiplier; };
void start(observer::LogSink sink) noexcept;
void stop() noexcept;
Settings settings() noexcept;
// Rejected input never changes existing settings. OFF is always accepted.
bool configure(bool remove_penalty, bool multiply, double multiplier) noexcept;
}


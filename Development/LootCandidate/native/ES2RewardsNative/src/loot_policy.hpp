#pragma once
#include "native_observer.hpp"
namespace es2::loot {
struct Settings { bool ready; bool remove_penalty; bool multiply; float multiplier; };
void start(observer::LogSink sink) noexcept;
void stop() noexcept;
Settings settings() noexcept;
bool configure(bool remove_penalty,bool multiply,double multiplier) noexcept;
}


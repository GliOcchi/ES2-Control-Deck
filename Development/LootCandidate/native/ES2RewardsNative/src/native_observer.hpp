#pragma once
#include <cstdint>

namespace es2::observer {
using LogSink = void (*)(const wchar_t*) noexcept;
// Opt-in, executable-locked, read-only implementation observer.
void start(LogSink sink) noexcept;
void stop() noexcept;
bool ready() noexcept;
// One owned, immutable callback pair, scoped strictly to a native InitLootDrop call.
struct InitScopeCallbacks {
    std::uint64_t (*enter)(void* component) noexcept;
    void (*leave)(std::uint64_t token) noexcept;
};
bool attach_init_scope(const InitScopeCallbacks* callbacks) noexcept;
void detach_init_scope(const InitScopeCallbacks* callbacks) noexcept;
}

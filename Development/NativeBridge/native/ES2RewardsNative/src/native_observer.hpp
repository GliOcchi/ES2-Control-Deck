#pragma once

namespace es2::observer {
using LogSink = void (*)(const wchar_t*) noexcept;
// Opt-in, executable-locked, read-only implementation observer.
void start(LogSink sink) noexcept;
void stop() noexcept;
bool ready() noexcept;
}

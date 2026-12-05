#pragma once
#include <atomic>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

// Engine-independent transaction core. No native address or live adapter here.
namespace es2::equipment {
enum class Mode { free_editor, normal_crafting };
enum class Result { pending, rejected, busy, attempted, verified, ambiguous };
struct Handle {
    std::uint32_t index{}, serial{};
    auto operator==(const Handle&) const -> bool = default;
};
struct Snapshot {
    Handle game_instance, player_data, inventory, item;
    std::string template_id;
    std::int32_t seed{}, level{};
    std::uint8_t rarity{}, grade{};
    // Exact selected/native state digest supplied by the eventual adapter.
    // Includes existing catalysts, attributes, original maps, chips and affix.
    std::string state_token;
    bool eligible{};
    auto operator==(const Snapshot&) const -> bool = default;
};
struct Request {
    Snapshot expected;
    std::string catalyst_id;
    Mode mode;
    Result result{Result::pending};
};
struct Verification {
    bool same_source_item{};
    bool exact_catalyst_change{};
    bool derived_state_confirmed{};
    // For free mode: no unintended resource debit. For normal mode: expected
    // native resource outcome, not a manual credit/remove correction.
    bool resources_confirmed{};
};
struct Backend {
    virtual ~Backend() = default;
    virtual auto on_game_thread() const noexcept -> bool = 0;
    virtual auto available(Mode) const noexcept -> bool = 0;
    // Must resolve through the current ship's inventory, not search any old
    // inventory by the supplied handle. Handles are comparison tokens, not pointers.
    virtual auto inspect(Handle inventory, Handle item) -> std::optional<Snapshot> = 0;
    // Fresh native compatibility and, for crafting, native affordability checks.
    // No mutation or fallback in this method. Failure refuses the transaction.
    virtual auto preflight(Mode, const Snapshot&, std::string_view catalyst) -> bool = 0;
    virtual auto apply_free(const Snapshot&, std::string_view) -> bool = 0;
    virtual auto apply_crafting(const Snapshot&, std::string_view) -> bool = 0;
    virtual auto verify(Mode, const Snapshot&, std::string_view) -> Verification = 0;
};
class Runner {
    std::atomic_flag busy_ = ATOMIC_FLAG_INIT;
public:
    auto execute(Request& request, Backend& backend) noexcept -> Result {
        // An off-thread call must not even inspect/mutate shared request state.
        if (!backend.on_game_thread()) return Result::rejected;
        if (request.result != Result::pending) return request.result;
        if (busy_.test_and_set()) return request.result=Result::busy;
        struct Release { std::atomic_flag& flag; ~Release(){flag.clear();} } release{busy_};
        // Consume before any callbacks: reentrant execution cannot repeat work.
        request.result=Result::rejected;
        bool attempted=false;
        try {
            // Freeze inputs across preflight/delegate callbacks. A mutable UI
            // request must never change the selected mode/target mid-execution.
            const auto mode=request.mode;
            const auto expected=request.expected;
            const auto catalyst=request.catalyst_id;
            if ((mode!=Mode::free_editor && mode!=Mode::normal_crafting)
                || !backend.available(mode) || catalyst.empty()
                || catalyst.size()>128 || catalyst=="None" || !expected.eligible)
                return request.result;
            if (expected.template_id.empty() || expected.state_token.empty()
                || expected.item.serial==0 || expected.inventory.serial==0
                || expected.game_instance.serial==0 || expected.player_data.serial==0
                || expected.rarity<1 || expected.rarity>6) return request.result;
            auto current=backend.inspect(expected.inventory,expected.item);
            if (!current || *current!=expected || !current->eligible) return request.result;
            if (!backend.preflight(mode,*current,catalyst)) return request.result;
            // Preflight may call engine code; validate again before effects.
            current=backend.inspect(expected.inventory,expected.item);
            if (!current || *current!=expected || !backend.on_game_thread()
                || !backend.available(mode)) return request.result;
            request.result=Result::attempted;
            attempted=true;
            // Native false is not a retry/fallback signal. Verify actual outcome.
            if (mode==Mode::free_editor) {
                (void)backend.apply_free(expected,catalyst);
            } else {
                (void)backend.apply_crafting(expected,catalyst);
            }
            const auto back=backend.verify(mode,expected,catalyst);
            request.result=back.same_source_item && back.exact_catalyst_change
                && back.derived_state_confirmed && back.resources_confirmed
                ? Result::verified : Result::ambiguous;
        } catch (...) {
            request.result=attempted ? Result::ambiguous : Result::rejected;
        }
        return request.result;
    }
};
} // namespace es2::equipment

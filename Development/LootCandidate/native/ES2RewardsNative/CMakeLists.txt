# V1 capabilities remain unavailable; observation and the separate XP experiment are opt-in.
set(TARGET ES2RewardsNative)
add_subdirectory(vendor/minhook)
enable_language(ASM_MASM)
add_library(${TARGET} SHARED src/main.cpp src/native_observer.cpp src/xp_policy.cpp src/loot_policy.cpp)
include(cmake/AddMasmObject.cmake)
es2_add_masm_object(${TARGET} xp_policy_adapter src/xp_policy.asm)
target_compile_features(${TARGET} PRIVATE cxx_std_23)
target_link_libraries(${TARGET} PUBLIC UE4SS PRIVATE es2_minhook bcrypt)

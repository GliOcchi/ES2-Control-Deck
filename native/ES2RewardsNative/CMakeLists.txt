# Bridge-only diagnostic build. Do not enable loot/XP hooks in this stage.
set(TARGET ES2RewardsNative)
add_library(${TARGET} SHARED src/main.cpp)
target_compile_features(${TARGET} PRIVATE cxx_std_23)
target_link_libraries(${TARGET} PUBLIC UE4SS)

# Reward capabilities remain unavailable. Native implementation observation is opt-in.
set(TARGET ES2RewardsNative)
add_subdirectory(vendor/minhook)
add_library(${TARGET} SHARED src/main.cpp src/native_observer.cpp)
target_compile_features(${TARGET} PRIVATE cxx_std_23)
target_link_libraries(${TARGET} PUBLIC UE4SS PRIVATE es2_minhook bcrypt)

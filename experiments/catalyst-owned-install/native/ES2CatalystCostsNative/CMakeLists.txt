set(TARGET ES2CatalystCostsNative)
add_library(${TARGET} SHARED src/main.cpp src/cost_reader.cpp)
target_compile_features(${TARGET} PRIVATE cxx_std_23)
target_link_libraries(${TARGET} PUBLIC UE4SS PRIVATE bcrypt)

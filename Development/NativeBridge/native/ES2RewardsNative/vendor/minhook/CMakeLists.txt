# MinHook 1.3.4, upstream commit c3fcafdc10146beb5919319d0683e44e3c30d537.
# Keep LICENSE.txt and the original per-file notices with redistributions.
add_library(es2_minhook STATIC src/buffer.c src/hook.c src/trampoline.c src/hde/hde64.c)
target_include_directories(es2_minhook PUBLIC include)
target_compile_definitions(es2_minhook PRIVATE WIN32_LEAN_AND_MEAN)

# Assemble outside target compile options: pinned UE4SS applies C++ flags to all targets.
# A custom command receives only ml64 arguments, including under multi-config VS builds.
function(es2_add_masm_object target name source)
    get_filename_component(source_abs "${source}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    set(object_dir "${CMAKE_CURRENT_BINARY_DIR}/es2_masm/$<CONFIG>")
    set(object_file "${object_dir}/${name}.obj")
    add_custom_command(OUTPUT "${object_file}"
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${object_dir}"
        COMMAND "${CMAKE_ASM_MASM_COMPILER}" /nologo /c /Fo "${object_file}" "${source_abs}"
        DEPENDS "${source_abs}"
        VERBATIM)
    set_source_files_properties("${object_file}" PROPERTIES GENERATED TRUE EXTERNAL_OBJECT TRUE)
    target_sources(${target} PRIVATE "${object_file}")
endfunction()


# Unit tests (#[test] functions). ctest compiles and runs each in its own directory.
# -O0 compiles several times faster and checks narrow_cast; the vectors below cover the
# optimized build.
foreach(name bus_tests blitter_tests chip_tests cpu_tests display_tests floppy_tests
        games_tests input_tests launcher_tests pacing_tests paula_tests screen_tests sprite_tests words_tests)
    set(workdir "${CMAKE_BINARY_DIR}/run/${name}")
    file(MAKE_DIRECTORY "${workdir}")
    set(flags)
    if(name STREQUAL "screen_tests")
        set(flags ${MLA500_SDL_FLAGS})
    endif()
    add_test(NAME ${name}
        COMMAND ${MLA500_MLANG} -O0 ${flags} --tests "${CMAKE_CURRENT_SOURCE_DIR}/${name}.mla"
        WORKING_DIRECTORY "${workdir}")
    set_tests_properties(${name} PROPERTIES LABELS unit)
endforeach()

set(workdir "${CMAKE_BINARY_DIR}/run/screen_tests_metal")
file(MAKE_DIRECTORY "${workdir}")
add_test(NAME screen_tests_metal
    COMMAND "${CMAKE_COMMAND}" -E env MLA500_TEST_METAL=1
        ${MLA500_MLANG} -O0 ${MLA500_SDL_FLAGS} --tests "${CMAKE_CURRENT_SOURCE_DIR}/screen_tests.mla"
    WORKING_DIRECTORY "${workdir}")
set_tests_properties(screen_tests_metal PROPERTIES LABELS unit)

# Machines without a usable GPU, such as some virtual ones, cannot run the filters.
set_tests_properties(screen_tests screen_tests_metal PROPERTIES SKIP_REGULAR_EXPRESSION "no GPU")

add_test(NAME cli_remote_control COMMAND "${CMAKE_CURRENT_SOURCE_DIR}/cli_test.sh" "${CMAKE_BINARY_DIR}")
set_tests_properties(cli_remote_control PROPERTIES LABELS unit SKIP_RETURN_CODE 77 TIMEOUT 60)

add_test(NAME launcher_options COMMAND "${CMAKE_CURRENT_SOURCE_DIR}/launcher_test.sh"
    "${CMAKE_BINARY_DIR}" "${PROJECT_SOURCE_DIR}")
set_tests_properties(launcher_options PROPERTIES LABELS unit TIMEOUT 60)

add_test(NAME cli_bad_filter COMMAND "${CMAKE_BINARY_DIR}/mla500" --demo --glow 101)
set_tests_properties(cli_bad_filter PROPERTIES LABELS unit
    PASS_REGULAR_EXPRESSION "--glow must be a whole number from 0 to 100")
# Any file that is not 901120 bytes long.
add_test(NAME cli_bad_disk COMMAND "${CMAKE_BINARY_DIR}/mla500" --demo --df0 "${CMAKE_CURRENT_LIST_FILE}")
set_tests_properties(cli_bad_disk PROPERTIES LABELS unit
    PASS_REGULAR_EXPRESSION "not an 880 KB ADF disk image")
add_test(NAME cli_version COMMAND "${CMAKE_BINARY_DIR}/mla500" --version)
set_tests_properties(cli_version PROPERTIES LABELS unit PASS_REGULAR_EXPRESSION "^mla500 ${PROJECT_VERSION}\n")

add_test(NAME release_scripts COMMAND "${CMAKE_CURRENT_SOURCE_DIR}/release_test.sh" "${PROJECT_SOURCE_DIR}/scripts")
set_tests_properties(release_scripts PROPERTIES LABELS unit)
# Stops when an update of SDL or mlang changes a licence.
add_test(NAME licenses COMMAND "${PROJECT_SOURCE_DIR}/scripts/update_licenses.sh" --check)
set_tests_properties(licenses PROPERTIES LABELS unit)

mla500_program(cpu_bench "${CMAKE_CURRENT_SOURCE_DIR}/cpu_bench.mla")

if(MLA500_CPU_VECTORS)
    mla500_program(m68k_vectors "${CMAKE_CURRENT_SOURCE_DIR}/m68k_vectors.mla")
    # One test per vector file, so `ctest -j` spreads them over the cores. The names are
    # listed in a file because the vectors are only downloaded during the build.
    file(STRINGS m68k_vectors.txt vector_names)
    foreach(name IN LISTS vector_names)
        add_test(NAME m68k_${name}
            COMMAND "${CMAKE_BINARY_DIR}/m68k_vectors" "${M68K_VECTORS_DIR}/${name}.json.bin")
        set_tests_properties(m68k_${name} PROPERTIES LABELS vectors)
    endforeach()
    # Catches files added to or missing from that list.
    add_test(NAME m68k_vector_list
        COMMAND "${CMAKE_COMMAND}" "-DDIR=${M68K_VECTORS_DIR}"
            "-DLIST=${CMAKE_CURRENT_SOURCE_DIR}/m68k_vectors.txt"
            -P "${CMAKE_CURRENT_SOURCE_DIR}/check_vector_list.cmake")
    set_tests_properties(m68k_vector_list PROPERTIES LABELS vectors)
endif()

set(MLA500_DATABASES ${MLA500_DATABASES} PARENT_SCOPE)
set(MLA500_TARGETS ${MLA500_TARGETS} PARENT_SCOPE)

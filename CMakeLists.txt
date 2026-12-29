cmake_minimum_required(VERSION 3.24)
# All native programs are MLang, compiled by the toolchain in subprojects/, so
# the top-level project needs no CMake language support.
# version.txt holds the version of the next release, and src/version.mla the same.
file(STRINGS version.txt MLA500_VERSION LIMIT_COUNT 1)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS version.txt)
project(mla500 VERSION ${MLA500_VERSION} LANGUAGES NONE)

if(NOT CMAKE_HOST_SYSTEM_NAME STREQUAL "Darwin" OR
   NOT CMAKE_HOST_SYSTEM_PROCESSOR STREQUAL "arm64")
    message(FATAL_ERROR "mla500 supports macOS on Apple Silicon (arm64) only.")
endif()

option(MLA500_CPU_VECTORS "Fetch the 68000 single-step test vectors (52 MB)" ON)

add_subdirectory(subprojects)

# ---- MLang programs ---------------------------------------------------------
#
# Each compilation writes mlang_commands.json (used by the MLang language server)
# into its working directory, so every program and test compiles in its own one.
# The files are merged into ${CMAKE_BINARY_DIR}/mlang_commands.json.

set(MLA500_SRC "${CMAKE_CURRENT_SOURCE_DIR}/src")
file(GLOB_RECURSE MLA500_SOURCES CONFIGURE_DEPENDS "${MLA500_SRC}/*.mla")
set(MLA500_MLANG "${CMAKE_COMMAND}" -E env "MLANG_MODULE_PATH=${MLA500_SRC}"
    "${MLANG_EXECUTABLE}" -Wno-unwrap -Wno-colon-if)
set(MLA500_DATABASES)

# mlang cannot call Objective-C, so the window with Apple's frameworks has a C interface.
set(MLA500_WINDOW "${CMAKE_BINARY_DIR}/libmla500window.a")
add_custom_command(
    OUTPUT "${MLA500_WINDOW}"
    COMMAND xcrun clang -c -O2 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Werror
        -mmacosx-version-min=26.0 -o window.o "${MLA500_SRC}/mac/window.m"
    COMMAND "${CMAKE_COMMAND}" -E rm -f "${MLA500_WINDOW}"
    COMMAND xcrun ar -rcs "${MLA500_WINDOW}" window.o
    DEPENDS "${MLA500_SRC}/mac/window.m"
    WORKING_DIRECTORY "${CMAKE_BINARY_DIR}"
    COMMENT "Compiling the window"
    VERBATIM)
add_custom_target(window ALL DEPENDS "${MLA500_WINDOW}")

# For programs that open a window.
set(MLA500_SDL_FLAGS -L "${SDL_LIBRARY_DIR}" -l SDL3
    "-Wl,-rpath,${SDL_LIBRARY_DIR}" -L "${CMAKE_BINARY_DIR}" -l mla500window
    -Wl,-framework,Cocoa -Wl,-framework,Carbon -Wl,-framework,Metal -Wl,-framework,QuartzCore
    -Wl,-framework,ImageIO)

# mla500_program(<name> <entry.mla> [flags...]) builds ${CMAKE_BINARY_DIR}/<name>.
function(mla500_program name entry)
    set(output "${CMAKE_BINARY_DIR}/${name}")
    set(workdir "${CMAKE_BINARY_DIR}/compile/${name}")
    file(MAKE_DIRECTORY "${workdir}")
    add_custom_command(
        OUTPUT "${output}" "${workdir}/mlang_commands.json"
        # mlang links every program to Homebrew's OpenSSL, which none of them uses.
        COMMAND ${MLA500_MLANG} -O2 -Wl,-dead_strip_dylibs ${ARGN} -o "${output}" "${entry}"
        DEPENDS mlang sdl window "${MLA500_WINDOW}" "${MLANG_EXECUTABLE}" "${entry}" ${MLA500_SOURCES}
        WORKING_DIRECTORY "${workdir}"
        COMMENT "Compiling ${name}"
        VERBATIM)
    # Named apart from the output file, which would be a cycle with Makefiles.
    add_custom_target(build-${name} ALL DEPENDS "${output}")
    set(MLA500_DATABASES ${MLA500_DATABASES} "${workdir}/mlang_commands.json" PARENT_SCOPE)
    set(MLA500_TARGETS ${MLA500_TARGETS} build-${name} PARENT_SCOPE)
endfunction()

mla500_program(mla500 "${MLA500_SRC}/main.mla" ${MLA500_SDL_FLAGS})
mla500_program(mla500cli "${MLA500_SRC}/cli.mla")
mla500_program(mla500launcher "${MLA500_SRC}/launcher.mla")

enable_testing()
add_subdirectory(tests)

string(REPLACE ";" "$<SEMICOLON>" merge_inputs "${MLA500_DATABASES}")
add_custom_command(
    OUTPUT "${CMAKE_BINARY_DIR}/mlang_commands.json"
    COMMAND "${CMAKE_COMMAND}" "-DOUTPUT=${CMAKE_BINARY_DIR}/mlang_commands.json"
        "-DINPUTS=${merge_inputs}"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/MergeMlangCommands.cmake"
    DEPENDS ${MLA500_DATABASES} cmake/MergeMlangCommands.cmake
    COMMENT "Merging mlang_commands.json"
    VERBATIM)
add_custom_target(mlang-commands ALL DEPENDS "${CMAKE_BINARY_DIR}/mlang_commands.json")
add_dependencies(mlang-commands ${MLA500_TARGETS})

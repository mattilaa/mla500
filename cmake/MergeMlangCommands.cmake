# Merge per-compilation mlang_commands.json files into one database.
#
# mlang writes mlang_commands.json (source files, module search paths and
# builtin tables for the MLang language server) into the working directory of
# each compilation. This script combines the databases of every MLang program
# and test into OUTPUT, keeping the first occurrence of each file and module path
# and taking the builtin tables from the first input.
#
#   cmake -DOUTPUT=<file> "-DINPUTS=<a.json;b.json;...>" -P MergeMlangCommands.cmake

cmake_minimum_required(VERSION 3.20)

if(NOT OUTPUT OR NOT INPUTS)
    message(FATAL_ERROR "MergeMlangCommands: OUTPUT and INPUTS are required")
endif()

set(merged "")
set(files)
set(module_paths)
foreach(input IN LISTS INPUTS)
    if(NOT EXISTS "${input}")
        message(WARNING "MergeMlangCommands: missing ${input}")
        continue()
    endif()
    file(READ "${input}" json)
    string(JSON kind ERROR_VARIABLE parse_error TYPE "${json}")
    if(parse_error OR NOT kind STREQUAL "OBJECT")
        message(WARNING "MergeMlangCommands: ignoring invalid ${input}")
        continue()
    endif()
    if(merged STREQUAL "")
        set(merged "${json}")
    endif()
    foreach(key IN ITEMS files module_paths)
        string(JSON count ERROR_VARIABLE missing LENGTH "${json}" ${key})
        if(missing OR count EQUAL 0)
            continue()
        endif()
        math(EXPR last "${count} - 1")
        foreach(i RANGE ${last})
            string(JSON item GET "${json}" ${key} ${i})
            if(NOT item IN_LIST ${key})
                list(APPEND ${key} "${item}")
            endif()
        endforeach()
    endforeach()
endforeach()

if(merged STREQUAL "")
    message(FATAL_ERROR "MergeMlangCommands: no valid input databases")
endif()

foreach(key IN ITEMS files module_paths)
    set(array "[]")
    set(index 0)
    foreach(item IN LISTS ${key})
        # Encode each path as a JSON string through string(JSON SET).
        string(JSON array SET "${array}" ${index} "\"${item}\"")
        math(EXPR index "${index} + 1")
    endforeach()
    string(JSON merged SET "${merged}" ${key} "${array}")
endforeach()

# Write only on change so editors and dependent steps do not see spurious updates.
set(previous "")
if(EXISTS "${OUTPUT}")
    file(READ "${OUTPUT}" previous)
endif()
if(NOT previous STREQUAL "${merged}\n")
    file(WRITE "${OUTPUT}" "${merged}\n")
endif()
list(LENGTH files file_count)
message(STATUS "mlang_commands.json: ${file_count} files -> ${OUTPUT}")

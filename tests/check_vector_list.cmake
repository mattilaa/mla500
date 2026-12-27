# Fails unless LIST names exactly the *.json.bin files in DIR.
file(STRINGS "${LIST}" listed)
file(GLOB files RELATIVE "${DIR}" "${DIR}/*.json.bin")
list(TRANSFORM files REPLACE "\\.json\\.bin$" "")
list(SORT files)
list(SORT listed)
if(NOT files STREQUAL listed)
    message(FATAL_ERROR "tests/m68k_vectors.txt does not match the files in ${DIR}")
endif()

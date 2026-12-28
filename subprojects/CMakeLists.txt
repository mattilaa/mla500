# Third-party subprojects, fetched and built at build time (not configure time).
#
# Sources are downloaded into subprojects/<name>/ (git-ignored). Build products
# stay in the CMake binary tree.

include(ExternalProject)

set(MLANG_VERSION "0.4.8")
set(MLANG_INSTALL_DIR "${CMAKE_BINARY_DIR}/subprojects/mlang-install")
set(MLANG_EXTRA_CMAKE_ARGS "" CACHE STRING
    "Extra CMake arguments for the MLang subproject (e.g. -DLLVM_DIR=...)")

# Only what mlang's install step needs: its default target also builds the
# legacy C++ mlangd server, which requires rapidjson.
ExternalProject_Add(mlang
    URL "https://github.com/mattilaa/mlang/archive/refs/tags/v${MLANG_VERSION}.tar.gz"
    URL_HASH "SHA256=cbacf296fb2454ce0db56205c22448b0cb2e85a6358b4366d115b56e25f26457"
    DOWNLOAD_EXTRACT_TIMESTAMP ON
    DOWNLOAD_DIR "${CMAKE_BINARY_DIR}/subprojects/download"
    SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/mlang"
    BINARY_DIR "${CMAKE_BINARY_DIR}/subprojects/mlang-build"
    INSTALL_DIR "${MLANG_INSTALL_DIR}"
    CMAKE_ARGS
        -DCMAKE_BUILD_TYPE=Release
        -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR>
        -DBUILD_TESTS=OFF
        -DMLANG_RELEASE_VERSION=${MLANG_VERSION}
        ${MLANG_EXTRA_CMAKE_ARGS}
    BUILD_COMMAND
        ${CMAKE_COMMAND} --build <BINARY_DIR> --config Release --parallel
            --target mlang mlang_std mlang-config mlang_format mlangd-mla mladbg
    INSTALL_COMMAND
        ${CMAKE_COMMAND} --install <BINARY_DIR> --config Release
    BUILD_BYPRODUCTS "${MLANG_INSTALL_DIR}/bin/mlang"
    USES_TERMINAL_BUILD ON
)

set(MLANG_EXECUTABLE "${MLANG_INSTALL_DIR}/bin/mlang" PARENT_SCOPE)

# Window, input and GPU access. Only the parts mla500 uses are built.
set(SDL_VERSION "3.4.22")
set(SDL_INSTALL_DIR "${CMAKE_BINARY_DIR}/subprojects/sdl-install")
ExternalProject_Add(sdl
    URL "https://github.com/libsdl-org/SDL/releases/download/release-${SDL_VERSION}/SDL3-${SDL_VERSION}.tar.gz"
    URL_HASH "SHA256=60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427"
    DOWNLOAD_EXTRACT_TIMESTAMP ON
    DOWNLOAD_DIR "${CMAKE_BINARY_DIR}/subprojects/download"
    SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/sdl"
    BINARY_DIR "${CMAKE_BINARY_DIR}/subprojects/sdl-build"
    INSTALL_DIR "${SDL_INSTALL_DIR}"
    CMAKE_ARGS
        -DCMAKE_BUILD_TYPE=Release
        -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR>
        -DSDL_SHARED=ON
        -DSDL_STATIC=OFF
        -DSDL_TEST_LIBRARY=OFF
        -DSDL_TESTS=OFF
        -DSDL_EXAMPLES=OFF
        -DSDL_INSTALL_DOCS=OFF
        -DSDL_CAMERA=OFF
        -DSDL_HAPTIC=OFF
        -DSDL_SENSOR=OFF
        # libusb is under the LGPL. SDL would load it where Homebrew has it.
        -DSDL_HIDAPI_LIBUSB=OFF
        # mla500 draws with Metal.
        -DSDL_VULKAN=OFF
        -DSDL_OPENGL=OFF
        -DSDL_OPENGLES=OFF
    BUILD_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR> --config Release --parallel
    INSTALL_COMMAND ${CMAKE_COMMAND} --install <BINARY_DIR> --config Release
    BUILD_BYPRODUCTS "${SDL_INSTALL_DIR}/lib/libSDL3.dylib"
)
set(SDL_LIBRARY_DIR "${SDL_INSTALL_DIR}/lib" PARENT_SCOPE)

if(MLA500_CPU_VECTORS)
    # 68000 single-instruction tests (MIT licence), data only.
    set(M68K_VECTORS_REV 64b253116a3de04aaac4346c43680960dc9b67e5)
    ExternalProject_Add(m68000-tests
        URL "https://github.com/SingleStepTests/m68000/archive/${M68K_VECTORS_REV}.tar.gz"
        URL_HASH "SHA256=6feef5467b764596bc03a84cd6a2be786e6a00f4ccb08d44322ff2bf3e0adb51"
        DOWNLOAD_EXTRACT_TIMESTAMP ON
        DOWNLOAD_DIR "${CMAKE_BINARY_DIR}/subprojects/download"
        SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/m68000-tests"
        CONFIGURE_COMMAND ""
        BUILD_COMMAND ""
        INSTALL_COMMAND ""
    )
    set(M68K_VECTORS_DIR "${CMAKE_CURRENT_SOURCE_DIR}/m68000-tests/v1" PARENT_SCOPE)
endif()

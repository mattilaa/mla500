# Third-party notices

mla500 is distributed under the [MIT License](LICENSE). The macOS installer also contains the work
listed here, which keeps its own licence. None of these licences applies to the code of mla500. The
installer shows the full texts and installs them as `THIRD_PARTY_LICENSES.txt`;
`packaging/macos/licenses.sh` collects them from the sources that were built.

| Component | Licence | Included in |
| --- | --- | --- |
| [mlang](https://github.com/mattilaa/mlang) 0.4.8: runtime, standard library and `tui` | MIT | the programs |
| [SDL](https://github.com/libsdl-org/SDL) 3.4.22 | zlib | `libSDL3.0.dylib` |
| [HIDAPI](https://github.com/libusb/hidapi) | original HIDAPI licence, chosen from three | SDL |
| yuv2rgb by Adrien Descamps | BSD 3-Clause | SDL |
| FreeBSD's mathematics library by Sun Microsystems | permissive, with notice | SDL |
| stb_image by Sean Barrett | MIT, chosen from two | SDL |
| miniz, dlmalloc | public domain | SDL |

HIDAPI may also be used under the GPL 3; mla500 does not choose that. SDL is built without libusb
(LGPL), and the programs are not linked to OpenSSL.

Used for building and testing, but not distributed: mlang's compiler with LLVM, Z3, zstd and OpenSSL,
and the [68000 test vectors](https://github.com/SingleStepTests/m68000) (MIT).

Kickstart and Amiga software are copyrighted and not included.

# Third-party notices

mla500 is distributed under the [MIT License](LICENSE). The macOS installer also contains the work
listed here, which keeps its own licence. None of these licences applies to the code of mla500. The
full texts are in [`licenses/`](licenses), and the installer shows and installs them.
`scripts/update_licenses.sh` copies them from the sources that are built.

| Component | Licence | Included in | Text |
| --- | --- | --- | --- |
| [mlang](https://github.com/mattilaa/mlang) 0.4.8: runtime, standard library and `tui` | MIT | the programs | [mlang.txt](licenses/mlang.txt) |
| [SDL](https://github.com/libsdl-org/SDL) 3.4.22 | zlib | `libSDL3.0.dylib` | [SDL.txt](licenses/SDL.txt) |
| [HIDAPI](https://github.com/libusb/hidapi) | original HIDAPI licence, chosen from three | SDL | [HIDAPI.txt](licenses/HIDAPI.txt) |
| yuv2rgb by Adrien Descamps | BSD 3-Clause | SDL | [yuv2rgb.txt](licenses/yuv2rgb.txt) |
| FreeBSD's mathematics library by Sun Microsystems | permissive, with notice | SDL | [Sun-libm.txt](licenses/Sun-libm.txt) |
| stb_image by Sean Barrett | MIT, chosen from two | SDL | [stb_image.txt](licenses/stb_image.txt) |
| miniz | public domain | SDL | [miniz.txt](licenses/miniz.txt) |
| dlmalloc by Doug Lea | public domain | SDL | [dlmalloc.txt](licenses/dlmalloc.txt) |

HIDAPI may also be used under the GPL 3; mla500 does not choose that. SDL is built without libusb
(LGPL), and the programs are not linked to OpenSSL.

Used for building and testing, but not distributed: mlang's compiler with LLVM, Z3, zstd and OpenSSL,
and the [68000 test vectors](https://github.com/SingleStepTests/m68000) (MIT).

Kickstart and Amiga software are copyrighted and not included.

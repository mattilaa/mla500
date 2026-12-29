# Third-party notices

mla500 is distributed under the [MIT License](LICENSE). The macOS installer also contains the work
listed here, which keeps its own licence. None of these licences applies to the code of mla500. The
full texts are in [`licenses/`](licenses), and the installer shows and installs them.
`scripts/update_licenses.sh` copies them from the sources that are built.

| Component | Licence | Included in | Text |
| --- | --- | --- | --- |
| [mlang](https://github.com/mattilaa/mlang) 0.4.8: runtime, standard library and `tui` | MIT | the programs | [mlang.txt](licenses/mlang.txt) |

The programs are not linked to OpenSSL.

Used for building and testing, but not distributed: mlang's compiler with LLVM, Z3, zstd and OpenSSL,
and the [68000 test vectors](https://github.com/SingleStepTests/m68000) (MIT).

Kickstart and Amiga software are copyrighted and not included.

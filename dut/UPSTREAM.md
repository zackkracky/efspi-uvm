# Upstream sources

Written by scripts/vendor.sh. Do not edit; re-run the script to re-vendor.
Files are unmodified copies; original headers are kept.

| Repo | Ref | Commit | Date |
|---|---|---|---|
| https://github.com/efabless/EF_SPI.git | main | 33584f03b7b928a18c146d9de489cac04c0db307 | 2025-02-06 |
| https://github.com/efabless/EF_IP_UTIL.git | EF_IP_UTIL-v1.0.0 | a2b3fb666b2e6e26d733c1086abd027871092cb8 | 2025-01-13 |

Not vendored: EF_SPI README.md (register table, part of the spec); read it at
https://github.com/efabless/EF_SPI/blob/33584f03b7b928a18c146d9de489cac04c0db307/README.md

| File | Licence |
|---|---|
| EF_SPI/hdl/rtl/EF_SPI.v | Apache-2.0 |
| EF_SPI/hdl/rtl/spi_master.v | LGPL-2.1-or-later |
| EF_SPI/hdl/rtl/bus_wrappers/EF_SPI_APB.v | Apache-2.0 |
| EF_SPI/EF_SPI.yaml | Apache-2.0 (info.license in the file) |
| EF_SPI/EF_SPI.pdf | not stated; upstream repo has no LICENSE file |
| EF_IP_UTIL/hdl/ef_util_lib.v | Apache-2.0 |

SHA-256, paths relative to this directory (checked by scripts/vendor.sh --check):

<!-- sha256-begin -->
```
0732348228eb54ca9dad2e6725367e89a6130533e6e2b4ce52b5dc15f653629e  EF_IP_UTIL/hdl/ef_util_lib.v
37abdd0dd960932505ce5f9794a16c3bbc383bc5073dce65c2dd7a1052ed1639  EF_SPI/EF_SPI.pdf
46836ca535325ddc930298767e81101eae45fb6ed2abc190a7ba130d26d50d94  EF_SPI/EF_SPI.yaml
20144103025c66b093caac32bd45fcacdd74a4862845a2315a7ebb052ce1d24a  EF_SPI/hdl/rtl/EF_SPI.v
278e7f77b7a6fdd24f5d2c95048ccf0177b62872ae585979d9664a82027a4d34  EF_SPI/hdl/rtl/bus_wrappers/EF_SPI_APB.v
acca9b10592c4f09ced838fbbb676b3b3939d0f529d96b4bf1ee0b8a4cd23ea0  EF_SPI/hdl/rtl/spi_master.v
d8ab400791224f71e0d29902e34516c30d435047e0dd009a551ec99d86a4b76f  rtl.f
```
<!-- sha256-end -->

# Test files

`m-bootloader-2.4-fm1-uboot.fwsc` is `fm1-uboot.fwsc` from m-bootloader's release
[v2.4](https://github.com/jvitkauskas/m-bootloader/releases/tag/v2.4), byte for byte, as its
`SHA256SUMS` lists it. Its installer is packed behind an unpacker, as every release's is from
2.3, so the tests check FM1Kit finds the bootloader inside it.

```
28fb1336dbff22882f545169d57afbb5a732eeb6268331aaa444f1c657b286d3  m-bootloader-2.4-fm1-uboot.fwsc
```

MIT License, Copyright (c) 2026 Julius Vitkauskas

Permission is hereby granted, free of charge, to any person obtaining a copy of this software
and associated documentation files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use, copy, modify, merge, publish,
distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or
substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

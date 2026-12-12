# CJK font assets

Hacki bundles one Noto Sans CJK and one Noto Serif CJK regular face. Each contains
Chinese, Japanese, and Korean glyphs, including the regional Han forms. These
are the full pan-CJK OpenType fonts, not Google Fonts' regional subsets or the
original Latin-only Noto Serif bundled elsewhere in this directory.

## Sources and license

The files are copied without font modifications from [notofonts/noto-cjk at
`f8d157532fbfaeda587e826d4cd5b21a49186f7c`](https://github.com/notofonts/noto-cjk/tree/f8d157532fbfaeda587e826d4cd5b21a49186f7c).
Only the destination filenames differ. No instancing or glyph subsetting is
performed.

| Bundled file | Pinned upstream path | SHA-256 |
| --- | --- | --- |
| `noto_sans_cjk/NotoSansCJK-Regular.otf` | `Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf` | `2c76254f6fc379fddfce0a7e84fb5385bb135d3e399294f6eeb6680d0365b74b` |
| `noto_serif_cjk/NotoSerifCJK-Regular.otf` | `Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-Regular.otf` | `2a2eae2628df83556c54018c41e20fa532c1b862c5256ae8b3f23feb918d12ca` |

Download these paths from
`https://raw.githubusercontent.com/notofonts/noto-cjk/f8d157532fbfaeda587e826d4cd5b21a49186f7c/`
to restore the bundled files. The upstream `Sans/LICENSE` and `Serif/LICENSE`
are included as `OFL.txt` beside the corresponding fonts, with trailing
whitespace removed. Both fonts use the SIL Open Font License 1.1.

## Regional glyph selection

The upstream [Sans download guide](https://github.com/notofonts/noto-cjk/blob/f8d157532fbfaeda587e826d4cd5b21a49186f7c/Sans/README.md#language-specific-otfs)
and [Serif download guide](https://github.com/notofonts/noto-cjk/blob/f8d157532fbfaeda587e826d4cd5b21a49186f7c/Serif/README.md#language-specific-otfs)
explain that a single language-specific OTF provides full character coverage
and regional glyph selection through language tagging and OpenType `locl`.

These files default to Simplified Chinese forms. Hacki supplies the selected
CJK locale when rendering so `locl` selects Japanese (`JAN`), Korean (`KOR`),
Simplified Chinese (`ZHS`), or Traditional Chinese (`ZHT`) forms as appropriate.
The fonts also contain Hong Kong (`ZHH`) forms. Without the locale, shared Han
characters would retain the default Chinese shapes even in Japanese text.

Each face has 65,535 glyphs; Sans maps 44,810 Unicode characters and Serif maps
44,777. Both contain Simplified/Traditional Chinese, kana, and Hangul glyphs.
The `locl` tables
include the five language systems under the Han, kana, and Hangul script tags.

## Size and offline behavior

The two regular faces total 40,980,444 bytes (39.08 MiB) before package
compression. A standalone ZIP using deflate level 6 is about 32.06 MiB;
final APK/IPA sizes depend on platform and build settings. One shared pair
avoids packaging four regional editions of each family.

All glyphs are bundled for immediate offline availability. The renderer
synthesizes bold from the regular faces when requested. The original Latin
font choices and assets remain available.

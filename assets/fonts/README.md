# CJK font assets

Noto Sans and Noto Serif provide visibly distinct sans-serif and serif choices
for Simplified Chinese (SC), Traditional Chinese (TC), Japanese (JP), and Korean
(KR). Unlike Hacki's original Latin fonts, these files contain the corresponding
CJK glyphs. Regional families retain the appropriate regional Han glyph shapes.

## Source and license

All eight source variable TTFs come from [google/fonts at
`97b86ff6f36da243cc5de16185f9e82eebec2970`](https://github.com/google/fonts/tree/97b86ff6f36da243cc5de16185f9e82eebec2970/ofl).
The source paths are `ofl/notosans{sc,tc,jp,kr}/NotoSans{SC,TC,JP,KR}[wght].ttf`
and `ofl/notoserif{sc,tc,jp,kr}/NotoSerif{SC,TC,JP,KR}[wght].ttf`.
Each corresponding `OFL.txt` is included beside its bundled fonts (trailing whitespace removed).
These fonts are distributed under the SIL Open Font License 1.1.

| Source filename | Source SHA-256 |
| --- | --- |
| `NotoSansSC[wght].ttf` | `a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da` |
| `NotoSansTC[wght].ttf` | `864727d210d54f2537bbe23b3a839436c3992af72de9322af5270897246bd44f` |
| `NotoSansJP[wght].ttf` | `c2f3b4d463500a2ddcd3849cded1fceeb9fd6d1c32e6cbecd568453ba50fc68f` |
| `NotoSansKR[wght].ttf` | `194018e6b2b293a7964f037b25c0249ce1418bc9ab3c971060a03aa57861e252` |
| `NotoSerifSC[wght].ttf` | `050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9` |
| `NotoSerifTC[wght].ttf` | `0077e18f57c6908f4a000969880940bdb0dad057c0e8d98b49dc364c3d1b09c6` |
| `NotoSerifJP[wght].ttf` | `2fd527ba12b6a44ec30d796d633360da0aeba6c5d4af1304ce12bb4dc15a7dfc` |
| `NotoSerifKR[wght].ttf` | `11f8d5de6f1b79195efba3828aaa2ec95c1178f5ae976fb23c8d53250a9938f3` |

## Rebuilding the bundled faces

Use Python and `fonttools==4.61.1`. Download each source TTF and its `OFL.txt`
from the pinned revision above. For example:

```sh
python -m pip install fonttools==4.61.1
fonttools varLib.instancer 'NotoSansSC[wght].ttf' wght=400 --update-name-table --output NotoSansSC-Regular.ttf
fonttools varLib.instancer 'NotoSansSC[wght].ttf' wght=700 --update-name-table --output NotoSansSC-Bold.ttf
```

Repeat for Sans/Serif and SC/TC/JP/KR, preserving the family and weight names.
Copy the resulting faces and the source license into `noto_sans_sc/`, etc.
The bundled static faces have updated Regular/Bold family/style metadata and
style bits, and weights 400/700. No glyph subsetting is performed: the Unicode
cmap of each face matches its full regional source font. This preserves coverage
for arbitrary story/comment text rather than only translated interface strings.

## Size and offline behavior

Bundling both weights for all four regions increases the installed font assets
by 153,571,768 bytes (146.46 MiB) before APK/IPA compression. A standalone
ZIP of these assets using deflate level 6 is approximately 79.66 MiB; final
package sizes depend on the platform and build settings. CJK fonts are substantially
larger than Latin fonts. Static faces provide explicit regular/bold rendering;
all glyphs are available immediately, including offline, without a font service
or a first-use network download. The original Latin font assets remain intact.

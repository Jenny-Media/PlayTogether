# 同桌棋院 · App Store artwork

The product page uses Header C. Search Results uses its own image, Search A.
Both designs work without localized copy in Simplified Chinese, Traditional
Chinese, US English, Mexican Spanish and Spanish for Spain.

| Placement | Source | Export | Pixels |
| --- | --- | --- | --- |
| Original Header C | [v1](originals/header-c-v1.png) | BoardGames-Header-C.png | 3840 × 1646 |
| Raised Header C | [v2](originals/header-c-v2.png) | BoardGames-Header-C-v2.png | 3840 × 1646 |
| Search Results A | [Search A](originals/search-a.png) | BoardGames-Search-A.png | 3840 × 2560 |

## Export

On macOS with ImageMagick 7 installed, run `./export.sh` here. It verifies
the source hashes, resamples the artwork, checks the dimensions and color
format, and prints the SHA-256 of each PNG. Generated files stay in the
ignored `Release/` directory. The script runs entirely locally.

Header C v1 and v2 are 1914 × 822 originals. Search A is 1536 × 1024.
The full-size exports use Lanczos resampling. The final PNG byte hashes
can vary with the ImageMagick and compression library versions.

## Check the framing

The original landscape preview on iPad and the iPhone Duo outer display
cut into the Go stones. In v2 the bases of the pieces sit about 11% of
the image height higher. Compare the two crops before changing the listing.
Look for both stones beside the knight and 帥, and check that the navigation
controls leave the pieces visible. Keep Search A assigned independently.

See Apple's [creative asset specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications)
and [Device Preview instructions](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-your-app-store-assets).

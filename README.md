# LinCity Rebuilt

LinCity Rebuilt is Jim Studt’s ground-up rewrite of the classic LinCity city simulation in Swift for Mac and iPad. It keeps the familiar game rules and adds new pixel art, native controls, and a guided tour.

Prebuilt versions are available on the App Store for Mac and iPad. [Download LinCity Rebuilt on the App Store](https://apps.apple.com/app/id6844822761) · [Official website](https://lincity-rebuilt.lunarware.com/)

Start with a small village or an empty map. Connect farms, homes, and industry, then deal with the problems that come with growth. Keep supplies moving, build a power grid, and make room for the waste. You can build a sustainable city, launch rockets to evacuate everyone, or keep playing at your own pace.

![A developed city in LinCity Rebuilt on Mac, with the Resources sidebar open](AppStore/Mac-DevelopedCity.png)

[See the iPad version](AppStore/iPad-DevelopedCity.png) · [Read what changed from the original](https://lincity-rebuilt.lunarware.com/deviations/)

## Build and run

Use Xcode 27 with the macOS and iPadOS 27 SDKs and the Metal Toolchain. Open [LinCity.xcodeproj](LinCity.xcodeproj) and choose a shared scheme.

| Scheme | Run destination |
| --- | --- |
| `LinCity` | My Mac, running macOS 27 or later |
| `LinCityPad` | An iPad simulator or an iPad running iPadOS 27 or later |
| `CitySimulation` | My Mac, for the simulation test suite |

Run either app scheme with **Product → Run**. The first launch opens a paused starter village. The **?** button opens Help and the Building Atlas. For details on the controls, rendering, and tile formats, see the [map and interface documentation](documentation/map-and-interface.md).

## License and credits

LinCity Rebuilt is [MIT licensed](LICENSE). The baseline for the rebuild was [LinCity 1.12.0](resources/lincity-1.12.0.tar.gz), which retains its GNU GPL version 2 license and original copyright notices. The apps ship with the rebuilt artwork. To play with the original artwork, choose **Classic** from the **Tile Set** menu to download it separately.

The [licensing and credits page](https://lincity-rebuilt.lunarware.com/licensing/) lists the original authors and credits the website artwork.
